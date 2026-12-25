#!/bin/bash
# Start Redis for the Campus Event Monitoring lab (local binary run).
# Binds 127.0.0.1 only, password from lab/.env (never committed).
set -e
LAB="$(cd "$(dirname "$0")" && pwd)"
source "$LAB/.env"
mkdir -p "$LAB/redis-data"
cd "$LAB"
./redis/redis-server "$LAB/../deployment/redis/redis.conf" \
    --requirepass "$REDIS_PASSWORD" \
    --dir "$LAB/redis-data" \
    > "$LAB/redis.log" 2>&1 &
echo $! > "$LAB/redis.pid"
sleep 1
./redis/redis-cli -a "$REDIS_PASSWORD" ping
echo "Redis started (pid $(cat "$LAB/redis.pid"))"
