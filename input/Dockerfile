# Sample Dockerfile — intentionally has several issues for the audit pipeline to find:
# 1. Single-stage build (no multi-stage)
# 2. Uses :latest tag
# 3. Runs as root (no USER directive)
# 4. No HEALTHCHECK
# 5. Installs packages without pinned versions
# 6. Copies everything including .git and node_modules

FROM node:latest

WORKDIR /app

# Install dependencies (no version pinning)
RUN apt-get update && apt-get install -y curl wget git

# Copy everything (including secrets, .git, etc.)
COPY . .

RUN npm install

RUN npm run build

# Expose multiple ports
EXPOSE 3000 9229 8080

CMD ["node", "dist/server.js"]
