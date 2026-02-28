# Multi-stage build for Node.js application
FROM node:18-alpine AS base

WORKDIR /app

# Copy package files
COPY package*.json ./

# Install production dependencies
RUN npm install --production

# Copy application code
COPY src/ src/

# Final stage
FROM node:18-alpine

WORKDIR /app

# Copy node_modules and src from base stage
COPY --from=base /app/node_modules node_modules
COPY --from=base /app/src src

# Expose port
EXPOSE 8080

# Health check
HEALTHCHECK --interval=10s --timeout=5s --retries=5 --start-period=30s \
  CMD node -e "require('http').get('http://localhost:8080/health', (r) => {if (r.statusCode !== 200) throw new Error(r.statusCode)})"

# Start application
CMD ["node", "src/server.js"]
