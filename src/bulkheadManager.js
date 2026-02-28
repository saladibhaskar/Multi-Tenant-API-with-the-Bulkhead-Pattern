/**
 * Thread Pool and Connection Pool Manager
 * Manages resource isolation per tenant tier
 */
const { Pool } = require('pg');
const CircuitBreaker = require('./circuitBreaker');
const RateLimiter = require('./rateLimiter');

class BulkheadManager {
  constructor(dbConfig) {
    this.tiers = {};
    this.dbConfig = dbConfig;
    this.initializeResourcePools();
  }

  initializeResourcePools() {
    // Configuration for each tier
    const tierConfig = {
      free: {
        maxConnections: 5,
        maxQueuedRequests: 10,
        threadPoolSize: 10,
        rateLimitRequests: 100,
        rateLimitWindowMs: 60000, // 1 minute
      },
      pro: {
        maxConnections: 20,
        maxQueuedRequests: 50,
        threadPoolSize: 30,
        rateLimitRequests: 1000,
        rateLimitWindowMs: 60000, // 1 minute
      },
      enterprise: {
        maxConnections: 50,
        maxQueuedRequests: 200,
        threadPoolSize: 60,
        rateLimitRequests: Infinity, // Unlimited
        rateLimitWindowMs: 60000,
      },
    };

    for (const tier in tierConfig) {
      const config = tierConfig[tier];
      
      // Create connection pool for the tier
      const pool = new Pool({
        ...this.dbConfig,
        max: config.maxConnections,
      });

      this.tiers[tier] = {
        connectionPool: pool,
        connectionStats: {
          active: 0,
          idle: config.maxConnections,
          pending: 0,
          max: config.maxConnections,
        },
        threadPool: {
          active: 0,
          queued: 0,
          poolSize: config.threadPoolSize,
        },
        rateLimiter: new RateLimiter(config.rateLimitRequests, config.rateLimitWindowMs),
        circuitBreaker: new CircuitBreaker({
          failureThreshold: 5,
          resetTimeout: 60000,
          successThreshold: 2,
        }),
        config,
        requestsInProgress: 0,
        requestsQueued: 0,
      };

      // Set up event listeners for connection pool
      pool.on('connect', () => {
        this.tiers[tier].connectionStats.idle--;
        this.tiers[tier].connectionStats.active++;
      });

      pool.on('remove', () => {
        this.tiers[tier].connectionStats.active--;
        this.tiers[tier].connectionStats.idle++;
      });
    }
  }

  /**
   * Get connection from tier's pool
   */
  async getConnection(tier) {
    if (!this.tiers[tier]) {
      throw new Error(`Invalid tier: ${tier}`);
    }

    const tierData = this.tiers[tier];
    tierData.requestsInProgress++;

    try {
      const client = await tierData.connectionPool.connect();
      return client;
    } catch (error) {
      tierData.requestsInProgress--;
      throw error;
    }
  }

  /**
   * Release connection back to the pool
   */
  releaseConnection(tier, client) {
    if (client) {
      client.release();
    }
    if (this.tiers[tier]) {
      this.tiers[tier].requestsInProgress--;
    }
  }

  /**
   * Check if request is rate limited
   */
  checkRateLimit(tier) {
    if (!this.tiers[tier]) {
      throw new Error(`Invalid tier: ${tier}`);
    }

    const tierData = this.tiers[tier];
    return tierData.rateLimiter.isAllowed(tier);
  }

  /**
   * Execute query with circuit breaker protection
   */
  async executeQuery(tier, query, params = []) {
    if (!this.tiers[tier]) {
      throw new Error(`Invalid tier: ${tier}`);
    }

    const tierData = this.tiers[tier];

    return tierData.circuitBreaker.execute(async () => {
      const client = await this.getConnection(tier);
      try {
        const result = await client.query(query, params);
        return result;
      } finally {
        this.releaseConnection(tier, client);
      }
    });
  }

  /**
   * Get metrics for all bulkheads
   */
  getMetrics() {
    const metrics = {};

    for (const tier in this.tiers) {
      const tierData = this.tiers[tier];
      const pool = tierData.connectionPool;
      const circuitBreakerState = tierData.circuitBreaker.getState();

      metrics[tier] = {
        connectionPool: {
          active: tierData.connectionStats.active,
          idle: tierData.connectionStats.idle,
          pending: tierData.connectionStats.pending,
          max: tierData.connectionStats.max,
          requestsInProgress: tierData.requestsInProgress,
        },
        threadPool: {
          active: tierData.threadPool.active,
          queued: tierData.threadPool.queued,
          poolSize: tierData.threadPool.poolSize,
        },
        circuitBreaker: {
          state: circuitBreakerState.state,
          failures: circuitBreakerState.failures,
          lastFailureTime: circuitBreakerState.lastFailureTime,
        },
        rateLimiter: {
          requestsThisWindow: tierData.rateLimiter.getRequestCount(),
          maxRequests: tierData.rateLimiter.maxRequests,
          remainingRequests: tierData.rateLimiter.getRemainingRequests(),
        },
      };
    }

    return metrics;
  }

  /**
   * Force an error for a specific tier (for testing circuit breaker)
   */
  forceError(tier) {
    if (!this.tiers[tier]) {
      throw new Error(`Invalid tier: ${tier}`);
    }
    this.tiers[tier].forceError = true;
  }

  /**
   * Check if error is forced for a tier
   */
  shouldForceError(tier) {
    if (!this.tiers[tier]) {
      return false;
    }
    const shouldForce = this.tiers[tier].forceError === true;
    this.tiers[tier].forceError = false; // Reset after single use
    return shouldForce;
  }

  /**
   * Shutdown all pools
   */
  async shutdown() {
    for (const tier in this.tiers) {
      await this.tiers[tier].connectionPool.end();
    }
  }
}

module.exports = BulkheadManager;
