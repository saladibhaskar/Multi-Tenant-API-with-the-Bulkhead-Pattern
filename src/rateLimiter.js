/**
 * In-Memory Rate Limiter using Token Bucket Algorithm
 */
class RateLimiter {
  constructor(maxRequests, windowMs) {
    this.maxRequests = maxRequests;
    this.windowMs = windowMs;
    this.requests = [];
  }

  /**
   * Check if a request is allowed
   */
  isAllowed(key) {
    const now = Date.now();
    const windowStart = now - this.windowMs;

    // Remove old requests outside the window
    this.requests = this.requests.filter(req => req.timestamp > windowStart);

    // Check if limit exceeded
    if (this.requests.length >= this.maxRequests) {
      return false;
    }

    // Record the new request
    this.requests.push({ timestamp: now, key });
    return true;
  }

  /**
   * Get current request count in the window
   */
  getRequestCount() {
    const now = Date.now();
    const windowStart = now - this.windowMs;
    return this.requests.filter(req => req.timestamp > windowStart).length;
  }

  /**
   * Get remaining requests in the window
   */
  getRemainingRequests() {
    return Math.max(0, this.maxRequests - this.getRequestCount());
  }
}

module.exports = RateLimiter;
