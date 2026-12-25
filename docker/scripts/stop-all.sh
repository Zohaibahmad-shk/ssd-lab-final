#!/bin/bash
# Stop all lab services started by start-*.sh.
LAB="$(cd "$(dirname "$0")" && pwd)"
for svc in pulsar kafka redis; do
    pidfile="$LAB/$svc.pid"
    if [ -f "$pidfile" ]; then
        pid=$(cat "$pidfile")
        if kill -0 "$pid" 2>/dev/null; then
            echo "stopping $svc (pid $pid)..."
            kill "$pid" 2>/dev/null || true
            sleep 2
            kill -9 "$pid" 2>/dev/null || true
        fi
        rm -f "$pidfile"
    fi
done
# Pulsar standalone also starts child JVMs; make sure none are left behind.
pkill -f "pulsar.*standalone" 2>/dev/null || true
pkill -f "kafka\.Kafka" 2>/dev/null || true
pkill -f "redis-server \*:6379" 2>/dev/null || true
echo "all lab services stopped"
