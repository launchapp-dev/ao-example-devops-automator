#!/usr/bin/env bash
# Sample deploy script — intentionally has several issues:
# 1. Hardcoded server IP addresses
# 2. No error handling (no set -e)
# 3. curl without certificate verification
# 4. Hardcoded credentials
# 5. No rollback procedure
# 6. Deploys to production directly

SERVER_IP="192.168.1.100"
BACKUP_SERVER="192.168.1.101"
DB_PASSWORD="SuperSecretPassword123"
APP_DIR="/app"

echo "Deploying to $SERVER_IP..."

# Pull latest code
ssh deploy@$SERVER_IP "cd $APP_DIR && git pull origin main"

# Install dependencies
ssh deploy@$SERVER_IP "cd $APP_DIR && npm install --production"

# Run database migrations
ssh deploy@$SERVER_IP "cd $APP_DIR && DB_PASSWORD=$DB_PASSWORD npm run migrate"

# Restart app
ssh deploy@$SERVER_IP "pm2 restart all"

# Health check without TLS verification
sleep 5
HEALTH=$(curl -k -s -o /dev/null -w "%{http_code}" https://$SERVER_IP/health)
if [ "$HEALTH" = "200" ]; then
    echo "Deploy successful!"
else
    echo "Health check returned $HEALTH — but continuing anyway"
fi

# Notify (no error handling)
curl -X POST https://hooks.example.com/deploy-notify \
  -d "{\"status\": \"deployed\", \"server\": \"$SERVER_IP\"}"

echo "Done."
