const express = require('express');
const bodyParser = require('body-parser');
require('dotenv').config();

const BulkheadManager = require('./bulkheadManager');

const app = express();
const port = process.env.API_PORT || 8080;

// Middleware
app.use(bodyParser.json());

// Database configuration
const dbConfig = {
  user: process.env.DB_USER || 'user',
  password: process.env.DB_PASSWORD || 'password',
  host: process.env.DB_HOST || 'db',
  port: process.env.DB_PORT || 5432,
  database: process.env.DB_NAME || 'tenantdb',
};

// Initialize Bulkhead Manager
let bulkheadManager;

/**
 * Health check endpoint
 */
app.get('/health', (req, res) => {
  res.status(200).json({ status: 'healthy' });
});

/**
 * Data retrieval endpoint with tenant tier isolation
 */
app.get('/api/data', async (req, res) => {
  const tier = req.get('X-Tenant-Tier');

  // Validate tenant tier
  if (!tier || !['free', 'pro', 'enterprise'].includes(tier)) {
    return res.status(400).json({
      error: 'Invalid or missing X-Tenant-Tier header',
      validTiers: ['free', 'pro', 'enterprise'],
    });
  }

  // Check for force_error parameter (for testing circuit breaker)
  const forceError = req.query.force_error === 'true';
  if (forceError) {
    bulkheadManager.forceError(tier);
  }

  // Check rate limit
  if (!bulkheadManager.checkRateLimit(tier)) {
    return res.status(429).json({
      error: 'Rate limit exceeded',
      tier,
      message: `${tier} tier is rate limited`,
    });
  }

  try {
    // Simulate forced error for circuit breaker testing
    if (bulkheadManager.shouldForceError(tier)) {
      throw new Error('Simulated database error for circuit breaker testing');
    }

    // Execute query with circuit breaker protection
    const result = await bulkheadManager.executeQuery(
      tier,
      'SELECT id, tier, payload, created_at FROM tenant_data WHERE tier = $1 ORDER BY created_at DESC LIMIT 10',
      [tier]
    );

    res.status(200).json(result.rows);
  } catch (error) {
    console.error(`Error fetching data for tier ${tier}:`, error.message);

    // Check if circuit breaker is open
    const metrics = bulkheadManager.getMetrics();
    const circuitBreakerState = metrics[tier].circuitBreaker.state;

    if (circuitBreakerState === 'OPEN') {
      return res.status(503).json({
        error: 'Service unavailable',
        tier,
        message: 'Circuit breaker is OPEN for this tier. Service temporarily unavailable.',
        circuitBreakerState,
      });
    }

    res.status(500).json({
      error: 'Internal server error',
      tier,
      message: error.message,
    });
  }
});

/**
 * Metrics endpoint - provides visibility into bulkheads
 */
app.get('/metrics/bulkheads', (req, res) => {
  const metrics = bulkheadManager.getMetrics();
  res.status(200).json(metrics);
});

/**
 * Initialize and start server
 */
async function startServer() {
  try {
    // Initialize bulkhead manager
    bulkheadManager = new BulkheadManager(dbConfig);

    // Test database connection
    const testClient = await bulkheadManager.getConnection('free');
    await testClient.query('SELECT NOW()');
    bulkheadManager.releaseConnection('free', testClient);

    console.log('✓ Database connection successful');

    // Start server
    const server = app.listen(port, () => {
      console.log(`API server listening on port ${port}`);
      console.log(`Database: ${dbConfig.host}:${dbConfig.port}/${dbConfig.database}`);
    });

    // Graceful shutdown
    process.on('SIGTERM', async () => {
      console.log('SIGTERM signal received: closing HTTP server');
      server.close(async () => {
        console.log('HTTP server closed');
        await bulkheadManager.shutdown();
        console.log('Connection pools closed');
        process.exit(0);
      });
    });

    process.on('SIGINT', async () => {
      console.log('SIGINT signal received: closing HTTP server');
      server.close(async () => {
        console.log('HTTP server closed');
        await bulkheadManager.shutdown();
        console.log('Connection pools closed');
        process.exit(0);
      });
    });
  } catch (error) {
    console.error('Failed to start server:', error);
    process.exit(1);
  }
}

startServer();

module.exports = app;
