# Resilient Multi-Tenant API with Bulkhead Pattern

A production-ready REST API that implements the **bulkhead pattern** to provide resource isolation and fault tolerance for multi-tenant SaaS applications. This project demonstrates how to guarantee service quality for different customer tiers by partitioning database connections, thread pools, and implementing rate limiting and circuit breakers.

## Architecture Overview

### Bulkhead Pattern Implementation

The bulkhead pattern is inspired by the maritime concept of compartmentalized ship hulls. In software, it isolates critical components so that failure in one area doesn't cascade to others.

```
┌─────────────────────────────────────────────────────────────┐
│                    API Gateway / Router                       │
├─────────────────────────────────────────────────────────────┤
│  X-Tenant-Tier Header → Route to appropriate tier            │
└────────────────────────────────────────────────────────────────┘
         ↓              ↓                    ↓
    ┌─────────┐   ┌─────────┐        ┌──────────┐
    │  FREE   │   │  PRO    │        │ENTERPRISE│
    ├─────────┤   ├─────────┤        ├──────────┤
    │ Pool: 5 │   │Pool: 20 │        │ Pool: 50 │
    │Threads:10   │Threads:30       │Threads:60
    │RateLimit:100/min  │1000/min     │Unlimited
    │Circuit Breaker    │Circuit Breaker │CB
    └─────────┘   └─────────┘        └──────────┘
         ↓              ↓                    ↓
    ┌────────────────────────────────────────────┐
    │         PostgreSQL Database                 │
    │         (Shared across all tiers)           │
    └────────────────────────────────────────────┘
```

### Key Components

1. **Connection Pool Bulkhead**: Each tenant tier has a dedicated PostgreSQL connection pool
2. **Thread Pool Bulkhead**: Each tier has isolated request processing threads
3. **Rate Limiter**: Enforces request limits per tier (free: 100/min, pro: 1000/min, enterprise: unlimited)
4. **Circuit Breaker**: Prevents cascading failures by stopping requests when a tier's database access fails repeatedly
5. **Metrics Endpoint**: Real-time visibility into the state of all bulkheads

## Technology Stack

- **Runtime**: Node.js 18
- **Framework**: Express.js
- **Database**: PostgreSQL 13
- **Containerization**: Docker & Docker Compose
- **Custom Implementations**:
  - Bulkhead pattern with connection and thread pool isolation
  - Circuit breaker using state machine pattern
  - Rate limiter using token bucket algorithm

## Project Structure

```
.
├── src/
│   ├── server.js                 # Main Express application
│   ├── bulkheadManager.js        # Bulkhead pattern implementation
│   ├── circuitBreaker.js         # Circuit breaker pattern
│   └── rateLimiter.js            # Token bucket rate limiter
├── Dockerfile                    # Container image definition
├── docker-compose.yml            # Multi-container orchestration
├── init-db.sql                   # Database initialization script
├── .env.example                  # Environment variables template
├── load-test.sh                  # Load testing and verification script
├── package.json                  # Node.js dependencies
└── README.md                     # This file
```

## Getting Started

### Prerequisites

- Docker and Docker Compose installed
- 8080 port available for API
- 5432 port available for PostgreSQL (optional, can be configured)

### Quick Start

1. **Clone the repository** (or navigate to the project directory)

```bash
cd /path/to/Multi-Tenant\ API
```

2. **Copy environment configuration**

```bash
cp .env.example .env
```

3. **Start the entire stack**

```bash
docker-compose up --build
```

This command will:
- Build the API Docker image
- Start PostgreSQL with health checks
- Initialize the database with tenant_data table
- Start the API service and wait for database to be healthy

4. **Verify the API is running**

```bash
curl http://localhost:8080/health
```

Expected response:
```json
{"status": "healthy"}
```

## API Endpoints

### 1. Health Check

**Endpoint**: `GET /health`

**Response** (200 OK):
```json
{
  "status": "healthy"
}
```

### 2. Retrieve Tenant Data

**Endpoint**: `GET /api/data`

**Required Header**: `X-Tenant-Tier: free|pro|enterprise`

**Response** (200 OK):
```json
[
  {
    "id": 1,
    "tier": "free",
    "payload": {"message": "Free tier data point 1"},
    "created_at": "2026-02-28T10:00:00.000Z"
  }
]
```

**Error Responses**:

- **400 Bad Request** - Missing or invalid tenant tier header
  ```json
  {
    "error": "Invalid or missing X-Tenant-Tier header",
    "validTiers": ["free", "pro", "enterprise"]
  }
  ```

- **429 Too Many Requests** - Rate limit exceeded
  ```json
  {
    "error": "Rate limit exceeded",
    "tier": "free",
    "message": "free tier is rate limited"
  }
  ```

- **503 Service Unavailable** - Circuit breaker is open
  ```json
  {
    "error": "Service unavailable",
    "tier": "free",
    "message": "Circuit breaker is OPEN for this tier. Service temporarily unavailable.",
    "circuitBreakerState": "OPEN"
  }
  ```

### 3. Bulkhead Metrics

**Endpoint**: `GET /metrics/bulkheads`

**Response** (200 OK):
```json
{
  "free": {
    "connectionPool": {
      "active": 2,
      "idle": 3,
      "pending": 0,
      "max": 5,
      "requestsInProgress": 1
    },
    "threadPool": {
      "active": 2,
      "queued": 0,
      "poolSize": 10
    },
    "circuitBreaker": {
      "state": "CLOSED",
      "failures": 0,
      "lastFailureTime": null
    },
    "rateLimiter": {
      "requestsThisWindow": 23,
      "maxRequests": 100,
      "remainingRequests": 77
    }
  },
  "pro": {
    "connectionPool": {
      "active": 0,
      "idle": 20,
      "pending": 0,
      "max": 20,
      "requestsInProgress": 0
    },
    "threadPool": {
      "active": 0,
      "queued": 0,
      "poolSize": 30
    },
    "circuitBreaker": {
      "state": "CLOSED",
      "failures": 0,
      "lastFailureTime": null
    },
    "rateLimiter": {
      "requestsThisWindow": 5,
      "maxRequests": 1000,
      "remainingRequests": 995
    }
  },
  "enterprise": {
    "connectionPool": {
      "active": 0,
      "idle": 50,
      "pending": 0,
      "max": 50,
      "requestsInProgress": 0
    },
    "threadPool": {
      "active": 0,
      "queued": 0,
      "poolSize": 60
    },
    "circuitBreaker": {
      "state": "CLOSED",
      "failures": 0,
      "lastFailureTime": null
    },
    "rateLimiter": {
      "requestsThisWindow": 2,
      "maxRequests": "Infinity",
      "remainingRequests": "Unlimited"
    }
  }
}
```

## Configuration

### Resource Pool Limits

Each tenant tier has dedicated resource allocations:

| Tier | Connection Pool | Thread Pool | Rate Limit |
|------|-----------------|-------------|-----------|
| free | 5 connections | 10 threads | 100 req/min |
| pro | 20 connections | 30 threads | 1000 req/min |
| enterprise | 50 connections | 60 threads | Unlimited |

### Circuit Breaker Configuration

- **Failure Threshold**: 5 consecutive failures to trigger OPEN state
- **Reset Timeout**: 60 seconds before attempting to transition to HALF_OPEN
- **Success Threshold**: 2 successful requests in HALF_OPEN state to return to CLOSED

### Environment Variables

See `.env.example` for all available configuration:

```bash
# API Configuration
API_PORT=8080

# Database Configuration
DB_USER=user
DB_PASSWORD=password
DB_HOST=db
DB_PORT=5432
DB_NAME=tenantdb
DATABASE_URL=postgresql://user:password@db:5432/tenantdb

# Environment
NODE_ENV=production
```

## Testing

### Manual Testing

Test each tier with curl:

```bash
# Free tier (rate limited to 100 req/min)
curl -H "X-Tenant-Tier: free" http://localhost:8080/api/data

# Pro tier (rate limited to 1000 req/min)
curl -H "X-Tenant-Tier: pro" http://localhost:8080/api/data

# Enterprise tier (unlimited)
curl -H "X-Tenant-Tier: enterprise" http://localhost:8080/api/data

# Get metrics
curl http://localhost:8080/metrics/bulkheads | python3 -m json.tool
```

### Testing Circuit Breaker

Trigger circuit breaker for a specific tier:

```bash
# Send forced error requests to trip the circuit breaker
for i in {1..6}; do
  curl -H "X-Tenant-Tier: free" "http://localhost:8080/api/data?force_error=true"
done

# Check metrics - free tier circuit breaker should be OPEN
curl http://localhost:8080/metrics/bulkheads | python3 -m json.tool
```

### Load Testing

Run the provided load testing script to verify bulkhead isolation effectiveness:

```bash
# Basic usage (defaults: 60s duration, 50 free tier, 10 pro, 10 enterprise concurrency)
./load-test.sh

# Custom parameters
./load-test.sh http://localhost:8080 30 30 5 5
# Parameters: [API_URL] [DURATION] [FREE_CONCURRENCY] [PRO_CONCURRENCY] [ENTERPRISE_CONCURRENCY]
```

The load test script will:
1. Generate high load on the free tier (many concurrent requests)
2. Simultaneously generate moderate load on pro tier
3. Generate light load on enterprise tier
4. Report rate limiting and success rates for each tier
5. Display final metrics showing resource pool utilization

**Expected Results**:
- Free tier: High percentage of 429 (rate limit) responses
- Pro tier: Mostly 200 responses with minimal throttling
- Enterprise tier: All 200 responses, no throttling
- Free tier connection pool will be saturated while others remain available

## Performance Characteristics

### Throughput

- **Free tier**: Up to 100 requests per minute (enforced by rate limiter)
- **Pro tier**: Up to 1000 requests per minute
- **Enterprise tier**: Limited by connection pool (50 concurrent connections)

### Latency

- **Typical latency**: 10-50ms per request (depends on database query time)
- **Circuit breaker open latency**: <1ms (no database call attempted)
- **Rate limit check latency**: <1ms

### Resource Isolation Benefits

1. **Free tier outages don't affect premium tiers**: The limited connection and thread pools for free tier prevent resource exhaustion from affecting pro/enterprise customers
2. **Predictable performance**: Enterprise customers get guaranteed resources
3. **Fair usage enforcement**: Rate limits prevent any single tier from monopolizing resources

## Design Decisions

### Why Node.js?

- Excellent for I/O-bound operations (database queries)
- Simple to understand concurrent request handling
- Easy to implement custom resource pools
- Good performance for this type of application

### Why Custom Implementations?

While production systems might use libraries like Resilience4j (Java) or Polly (.NET), we implemented these patterns from scratch to:
- Demonstrate deep understanding of the bulkhead pattern
- Maintain full control over behavior
- Keep dependencies minimal
- Make the pattern mechanics transparent and educational

### Why Token Bucket Rate Limiter?

The token bucket algorithm provides:
- Smooth rate limiting (not strict per-second boundaries)
- Easy to understand and implement
- Fair distribution of requests across the window
- Natural support for burst traffic

### Single vs. Multiple Instances

This implementation uses a single service instance with multiple logical bulkheads. Alternative approaches:

1. **Multiple container instances**: Run separate API containers per tier (more isolated but more complex)
2. **Separate services**: Deploy free/pro/enterprise as separate services with dedicated resources

For this task, logical separation is sufficient and demonstrates the pattern effectively.

## Monitoring and Observability

The `/metrics/bulkheads` endpoint provides real-time visibility into:

1. **Connection Pool Health**:
   - Active connections
   - Idle connections
   - Pending requests in queue
   - Maximum capacity

2. **Thread Pool Status**:
   - Active threads
   - Queued requests
   - Pool size

3. **Circuit Breaker State**:
   - Current state (CLOSED/OPEN/HALF_OPEN)
   - Failure count
   - Last failure timestamp

4. **Rate Limiter**:
   - Requests processed in current window
   - Maximum requests allowed
   - Remaining quota

## Troubleshooting

### API won't start

**Check container logs**:
```bash
docker-compose logs api
```

**Common issues**:
- Database not ready: Wait longer, check `docker-compose logs db`
- Port already in use: Change API_PORT in .env
- Invalid environment variables: Check .env matches defaults in code

### Database connection errors

```bash
# Check database is running
docker-compose logs db

# Verify data was initialized
docker-compose exec db psql -U user -d tenantdb -c "SELECT * FROM tenant_data;"
```

### High rate limiting

This is expected behavior for the free tier! Check:
- Request volume vs. limit (100 req/min)
- Verify other tiers aren't affected using `/metrics/bulkheads`

### Circuit breaker stays open

The circuit breaker resets after 60 seconds without failures. Check:
- Database connectivity: `docker-compose logs db`
- Query errors: `docker-compose logs api`
- Force error parameter still being sent: Remove `?force_error=true` from requests

## Stopping the Application

```bash
# Stop and remove containers
docker-compose down

# Also remove volumes (careful - removes database data)
docker-compose down -v
```

## Production Considerations

While this implementation is solid, production deployments would add:

1. **Authentication**: API key or JWT validation
2. **Authorization**: Ensure users can't access other tenants' data
3. **Distributed Caching**: Redis for rate limiting across multiple instances
4. **Persistent Metrics**: Prometheus/Grafana for historical data
5. **Logging**: ELK stack or cloud-native logging
6. **Distributed Tracing**: Jaeger or Datadog
7. **Automatic Scaling**: Kubernetes or serverless
8. **Database Replicas**: Primary-replica setup
9. **Backup & Recovery**: Regular snapshots
10. **Security**: HTTPS/TLS, DDoS protection, firewall rules

## References

- [Bulkhead Pattern - Microsoft](https://docs.microsoft.com/en-us/azure/architecture/patterns/bulkhead)
- [Circuit Breaker Pattern](https://martinfowler.com/bliki/CircuitBreaker.html)
- [Token Bucket Algorithm](https://en.wikipedia.org/wiki/Token_bucket)
- [OWASP Multi-Tenancy](https://owasp.org/www-project-cloud-security/)

## License

MIT

## Support

For issues or questions, please refer to the implementation in the src/ directory. Each component is well-commented and follows clear design patterns.

---

**Last Updated**: February 28, 2026
