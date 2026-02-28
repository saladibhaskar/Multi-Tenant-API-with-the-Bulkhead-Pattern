#!/bin/bash

# Load Testing Script for Multi-Tenant Bulkhead API
# This script demonstrates the effectiveness of resource isolation

set -e

API_URL="${1:-http://localhost:8080}"
DURATION="${2:-60}"
FREE_TIER_CONCURRENCY="${3:-50}"
PRO_TIER_CONCURRENCY="${4:-10}"
ENTERPRISE_TIER_CONCURRENCY="${5:-10}"

echo "=========================================="
echo "Multi-Tenant Bulkhead Load Test Script"
echo "=========================================="
echo "API URL: $API_URL"
echo "Test Duration: ${DURATION}s"
echo "Free tier concurrency: $FREE_TIER_CONCURRENCY requests"
echo "Pro tier concurrency: $PRO_TIER_CONCURRENCY requests"
echo "Enterprise tier concurrency: $ENTERPRISE_TIER_CONCURRENCY requests"
echo "=========================================="
echo ""

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Function to test API health
check_api_health() {
  local response=$(curl -s -w "\n%{http_code}" "$API_URL/health")
  local http_code=$(echo "$response" | tail -1)
  
  if [ "$http_code" -eq 200 ]; then
    echo -e "${GREEN}✓${NC} API is healthy"
    return 0
  else
    echo -e "${RED}✗${NC} API returned HTTP $http_code"
    return 1
  fi
}

# Function to get current metrics
get_metrics() {
  curl -s "$API_URL/metrics/bulkheads" | python3 -m json.tool 2>/dev/null || echo "Failed to fetch metrics"
}

# Function to make a request to a specific tier
make_request() {
  local tier=$1
  local endpoint="$API_URL/api/data"
  
  local response=$(curl -s -w "\n%{http_code}" \
    -H "X-Tenant-Tier: $tier" \
    "$endpoint")
  
  local http_code=$(echo "$response" | tail -1)
  echo "$http_code"
}

# Function to count requests by status code
count_requests() {
  local tier=$1
  local num_requests=$2
  local timeout=$3
  
  local success=0
  local rate_limited=0
  local errors=0
  local start_time=$(date +%s)
  
  echo -e "\n${BLUE}Testing $tier tier with $num_requests concurrent requests for ${timeout}s...${NC}"
  
  for i in $(seq 1 $num_requests); do
    (
      for ((j=0; j<20; j++)); do
        response=$(make_request "$tier")
        case $response in
          200) ((success++)) ;;
          429) ((rate_limited++)) ;;
          503) ((errors++)) ;;
          *) ((errors++)) ;;
        esac
        
        current_time=$(date +%s)
        if [ $((current_time - start_time)) -gt $timeout ]; then
          break
        fi
      done
    ) &
  done
  
  # Wait for all background processes
  wait
  
  echo -e "${GREEN}Success (200): $success${NC}"
  echo -e "${YELLOW}Rate Limited (429): $rate_limited${NC}"
  echo -e "${RED}Errors/Unavailable (503/5xx): $errors${NC}"
}

# Main test execution
echo -e "${BLUE}Step 1: Checking API health...${NC}"
check_api_health || { echo "API is not reachable"; exit 1; }

echo -e "\n${BLUE}Step 2: Fetching initial metrics...${NC}"
echo "Initial Metrics:"
get_metrics

echo -e "\n${BLUE}Step 3: Generating load...${NC}"
echo "Starting concurrent requests for $DURATION seconds..."

# Run load tests concurrently
(
  count_requests "free" "$FREE_TIER_CONCURRENCY" "$DURATION"
) &
FREE_PID=$!

(
  sleep 5  # Offset to see the effect more clearly
  count_requests "pro" "$PRO_TIER_CONCURRENCY" "$((DURATION - 5))"
) &
PRO_PID=$!

(
  sleep 10
  count_requests "enterprise" "$ENTERPRISE_TIER_CONCURRENCY" "$((DURATION - 10))"
) &
ENTERPRISE_PID=$!

# Wait for all tests to complete
wait $FREE_PID $PRO_PID $ENTERPRISE_PID 2>/dev/null || true

echo -e "\n${BLUE}Step 4: Load test completed. Fetching final metrics...${NC}"
echo "Final Metrics:"
get_metrics

echo -e "\n${BLUE}Step 5: Analysis${NC}"
echo "=========================================="
echo "Expected Results:"
echo "- Free tier: Should see significant rate limiting (429 errors)"
echo "- Pro tier: Should mostly succeed with minimal throttling"
echo "- Enterprise tier: Should have all requests succeed (200)"
echo "=========================================="
echo -e "\n${GREEN}Load test completed!${NC}\n"
