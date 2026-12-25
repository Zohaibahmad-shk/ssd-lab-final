#!/bin/bash
# Start Pulsar standalone for the Campus Event Monitoring lab.
# Small heap on purpose: this lab machine has very little free RAM.
# Binds 127.0.0.1 only (bindAddress + advertisedAddress in pulsar-standalone.conf).
set -e
LAB="$(cd "$(dirname "$0")" && pwd)"
export JAVA_HOME="$LAB/jdk17"
export PATH="$JAVA_HOME/bin:$PATH"
export PULSAR_MEM="-Xms256m -Xmx512m -XX:MaxDirectMemorySize=128m"
export PULSAR_EXTRA_OPTS="-Djava.net.preferIPv4Stack=true"  # sandbox fix: JVM IPv6 loopback is intercepted (see NOTES.md)
cd "$LAB/pulsar"
# Keep all Pulsar data inside the lab directory.
mkdir -p "$LAB/pulsar-data/metadata" "$LAB/pulsar-data/bookkeeper"
# -a sets the advertised address; -c points at our localhost-only config;
# -nfw/-nss skip the functions worker and stream storage to save RAM.
# NOTE: 'pulsar standalone' has NO --advertised-listeners flag (it errors out).
nohup bin/pulsar standalone -a 127.0.0.1 -c "$LAB/pulsar-standalone.conf" \
    --metadata-dir "$LAB/pulsar-data/metadata" \
    --bookkeeper-dir "$LAB/pulsar-data/bookkeeper" \
    -nfw -nss \
    > "$LAB/pulsar.log" 2>&1 &
echo $! > "$LAB/pulsar.pid"
echo "Pulsar starting (pid $(cat "$LAB/pulsar.pid")). Waiting for port 6650..."
for i in $(seq 1 120); do
    if (echo > /dev/tcp/127.0.0.1/6650) 2>/dev/null; then
        echo "Pulsar is up."
        exit 0
    fi
    sleep 2
done
echo "Pulsar did not come up in 240 s - see $LAB/pulsar.log"
exit 1
