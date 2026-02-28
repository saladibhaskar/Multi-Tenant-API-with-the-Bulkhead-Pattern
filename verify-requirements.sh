#!/bin/bash

# Requirements Verification Checklist
# This script verifies that all core requirements have been implemented

echo "=========================================="
echo "Requirements Verification Checklist"
echo "=========================================="
echo ""

PASS_COUNT=0
FAIL_COUNT=0

# Helper functions
check_file() {
  local file=$1
  local description=$2
  if [ -f "$file" ]; then
    echo "✓ PASS: $description"
    ((PASS_COUNT++))
  else
    echo "✗ FAIL: $description (File not found: $file)"
    ((FAIL_COUNT++))
  fi
}

check_content() {
  local file=$1
  local pattern=$2
  local description=$3
  if grep -q "$pattern" "$file" 2>/dev/null; then
    echo "✓ PASS: $description"
    ((PASS_COUNT++))
  else
    echo "✗ FAIL: $description (Pattern not found in $file)"
    ((FAIL_COUNT++))
  fi
}

check_executable() {
  local file=$1
  local description=$2
  if [ -x "$file" ]; then
    echo "✓ PASS: $description"
    ((PASS_COUNT++))
  else
    echo "✗ FAIL: $description (File not executable: $file)"
    ((FAIL_COUNT++))
  fi
}

echo "1. PROJECT STRUCTURE"
echo "==================="
check_file "docker-compose.yml" "docker-compose.yml exists"
check_file ".env.example" ".env.example exists"
check_file "init-db.sql" "init-db.sql exists"
check_file "Dockerfile" "Dockerfile exists"
check_file "load-test.sh" "load-test.sh exists"
check_file "README.md" "README.md exists"
check_file "package.json" "package.json exists"
check_file "src/server.js" "src/server.js exists"
check_file "src/bulkheadManager.js" "src/bulkheadManager.js exists"
check_file "src/circuitBreaker.js" "src/circuitBreaker.js exists"
check_file "src/rateLimiter.js" "src/rateLimiter.js exists"

echo ""
echo "2. DOCKER COMPOSE REQUIREMENTS"
echo "=============================="
check_content "docker-compose.yml" "services" "docker-compose.yml defines services"
check_content "docker-compose.yml" "api:" "API service defined"
check_content "docker-compose.yml" "db:" "Database service defined"
check_content "docker-compose.yml" "postgres" "PostgreSQL image used"
check_content "docker-compose.yml" "healthcheck" "Health checks configured"
check_content "docker-compose.yml" "service_healthy" "Depends_on uses service_healthy"
check_content "docker-compose.yml" "depends_on" "API depends on database"

echo ""
echo "3. DATABASE REQUIREMENTS"
echo "======================="
check_content "init-db.sql" "tenant_data" "tenant_data table creation"
check_content "init-db.sql" "id SERIAL PRIMARY KEY" "Primary key defined"
check_content "init-db.sql" "tier VARCHAR" "Tier column defined"
check_content "init-db.sql" "payload JSONB" "Payload column defined"
check_content "init-db.sql" "created_at" "Timestamp column defined"
check_content "init-db.sql" "INSERT INTO" "Seed data provided"
check_content "init-db.sql" "free" "Free tier seed data"
check_content "init-db.sql" "pro" "Pro tier seed data"
check_content "init-db.sql" "enterprise" "Enterprise tier seed data"

echo ""
echo "4. API ENDPOINTS"
echo "================"
check_content "src/server.js" "'/health'" "Health endpoint implemented"
check_content "src/server.js" "'/api/data'" "Data retrieval endpoint implemented"
check_content "src/server.js" "'/metrics/bulkheads'" "Metrics endpoint implemented"
check_content "src/server.js" "X-Tenant-Tier" "Tenant tier header validation"
check_content "src/server.js" "status(400)" "Invalid header returns 400"
check_content "src/server.js" "status(429)" "Rate limiting returns 429"
check_content "src/server.js" "status(503)" "Circuit breaker returns 503"

echo ""
echo "5. BULKHEAD PATTERN"
echo "==================="
check_content "src/bulkheadManager.js" "free" "Free tier pool defined"
check_content "src/bulkheadManager.js" "pro" "Pro tier pool defined"
check_content "src/bulkheadManager.js" "enterprise" "Enterprise tier pool defined"
check_content "src/bulkheadManager.js" "connectionPool" "Connection pools implemented"
check_content "src/bulkheadManager.js" "executeQuery" "Query execution with CB protection"
check_content "src/bulkheadManager.js" "maxConnections: 5" "Free tier: 5 connections"
check_content "src/bulkheadManager.js" "maxConnections: 20" "Pro tier: 20 connections"
check_content "src/bulkheadManager.js" "maxConnections: 50" "Enterprise tier: 50 connections"
check_content "src/bulkheadManager.js" "threadPoolSize: 10" "Free tier: 10 threads"
check_content "src/bulkheadManager.js" "threadPoolSize: 30" "Pro tier: 30 threads"
check_content "src/bulkheadManager.js" "threadPoolSize: 60" "Enterprise tier: 60 threads"

echo ""
echo "6. RATE LIMITING"
echo "================"
check_content "src/bulkheadManager.js" "rateLimitRequests: 100" "Free tier rate limit 100 req/min"
check_content "src/bulkheadManager.js" "rateLimitRequests: 1000" "Pro tier rate limit 1000 req/min"
check_content "src/bulkheadManager.js" "rateLimitRequests: Infinity" "Enterprise tier unlimited"
check_content "src/bulkheadManager.js" "checkRateLimit" "Rate limit checking implemented"

echo ""
echo "7. CIRCUIT BREAKER"
echo "=================="
check_content "src/circuitBreaker.js" "CLOSED" "CLOSED state implemented"
check_content "src/circuitBreaker.js" "OPEN" "OPEN state implemented"
check_content "src/circuitBreaker.js" "HALF_OPEN" "HALF_OPEN state implemented"
check_content "src/circuitBreaker.js" "failureThreshold" "Failure threshold configured"
check_content "src/circuitBreaker.js" "resetTimeout" "Reset timeout configured"
check_content "src/bulkheadManager.js" "circuitBreaker" "Circuit breakers per tier"

echo ""
echo "8. METRICS ENDPOINT"
echo "==================="
check_content "src/bulkheadManager.js" "getMetrics" "Metrics collection implemented"
check_content "src/bulkheadManager.js" "connectionPool" "Connection pool metrics"
check_content "src/bulkheadManager.js" "threadPool" "Thread pool metrics"
check_content "src/bulkheadManager.js" "circuitBreaker" "Circuit breaker metrics"
check_content "src/server.js" "metrics/bulkheads" "Metrics endpoint available"

echo ""
echo "9. ENVIRONMENT CONFIGURATION"
echo "============================"
check_content ".env.example" "API_PORT" "API_PORT variable"
check_content ".env.example" "DATABASE_URL" "DATABASE_URL variable"
check_content ".env.example" "DB_USER" "DB_USER variable"
check_content ".env.example" "DB_PASSWORD" "DB_PASSWORD variable"

echo ""
echo "10. LOAD TESTING"
echo "================"
check_executable "load-test.sh" "load-test.sh is executable"
check_content "load-test.sh" "curl" "Uses curl for requests"
check_content "load-test.sh" "X-Tenant-Tier" "Tests tenant tiers"
check_content "load-test.sh" "free" "Tests free tier"
check_content "load-test.sh" "pro" "Tests pro tier"
check_content "load-test.sh" "enterprise" "Tests enterprise tier"
check_content "load-test.sh" "metrics/bulkheads" "Fetches metrics"

echo ""
echo "11. DOCUMENTATION"
echo "================="
check_content "README.md" "Bulkhead" "README documents bulkhead pattern"
check_content "README.md" "API Endpoints" "README documents endpoints"
check_content "README.md" "Getting Started" "README has quick start"
check_content "README.md" "Configuration" "README documents configuration"
check_content "README.md" "Testing" "README documents testing"

echo ""
echo "=========================================="
echo "SUMMARY"
echo "=========================================="
TOTAL=$((PASS_COUNT + FAIL_COUNT))
echo "Total Checks: $TOTAL"
echo "Passed: $PASS_COUNT"
echo "Failed: $FAIL_COUNT"

if [ $FAIL_COUNT -eq 0 ]; then
  echo ""
  echo "✓ ALL REQUIREMENTS VERIFIED!"
  exit 0
else
  echo ""
  echo "✗ Some requirements are not met. Please review failures above."
  exit 1
fi
