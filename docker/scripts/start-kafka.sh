#!/bin/bash
# Start Kafka (KRaft, single node) for the Campus Event Monitoring lab.
# Small heap on purpose: this lab machine has very little free RAM.
# Binds 127.0.0.1 only.
set -e
LAB="$(cd "$(dirname "$0")" && pwd)"
export JAVA_HOME="$LAB/jdk17"
export PATH="$JAVA_HOME/bin:$PATH"
export KAFKA_HEAP_OPTS="-Xmx1024M -Xms512M"
export KAFKA_OPTS="-Djava.net.preferIPv4Stack=true"  # sandbox fix: JVM IPv6 loopback is intercepted (see NOTES.md)
mkdir -p "$LAB/kafka-data"
# Run from the lab directory so the relative log.dirs in server.properties
# (kafka-data) resolves to $LAB/kafka-data.
cd "$LAB"
# Format the KRaft storage once (skipped if already formatted).
if [ ! -f "$LAB/kafka-data/.formatted" ]; then
    CLUSTER_ID="$(kafka/bin/kafka-storage.sh random-uuid)"
    kafka/bin/kafka-storage.sh format -t "$CLUSTER_ID" -c "$LAB/../deployment/kafka/server.properties"
    touch "$LAB/kafka-data/.formatted"
fi
nohup kafka/bin/kafka-server-start.sh "$LAB/../deployment/kafka/server.properties" \
    > "$LAB/kafka.log" 2>&1 &
echo $! > "$LAB/kafka.pid"
echo "Kafka starting (pid $(cat "$LAB/kafka.pid")). Waiting for it to listen on 9092..."
for i in $(seq 1 150); do
    if (echo > /dev/tcp/127.0.0.1/9092) 2>/dev/null; then
        echo "Kafka is up."
        exit 0
    fi
    sleep 2
done
echo "Kafka did not come up in 300 s - see $LAB/kafka.log"
exit 1
