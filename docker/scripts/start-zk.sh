#!/bin/bash
# Start Zookeeper + Kafka broker (Zookeeper mode) for the lab.
# Used because the KRaft broker hit a repeatable OutOfMemoryError in the
# controller-registration channel on this low-memory lab machine.
# Binds 127.0.0.1 only.
set -e
LAB="$(cd "$(dirname "$0")" && pwd)"
export JAVA_HOME="$LAB/jdk17"
export PATH="$JAVA_HOME/bin:$PATH"
mkdir -p "$LAB/zookeeper-data" "$LAB/kafka-data-zk"
cd "$LAB/kafka"
export KAFKA_HEAP_OPTS="-Xmx256M -Xms128M"
nohup bin/zookeeper-server-start.sh "$LAB/zookeeper.properties" \
    > "$LAB/zookeeper.log" 2>&1 &
echo $! > "$LAB/zookeeper.pid"
echo "Zookeeper starting (pid $(cat "$LAB/zookeeper.pid")). Waiting for 2181..."
for i in $(seq 1 30); do
    if (echo > /dev/tcp/127.0.0.1/2181) 2>/dev/null; then
        echo "Zookeeper is up."
        break
    fi
    sleep 2
done
export KAFKA_HEAP_OPTS="-Xmx1024M -Xms512M"
nohup bin/kafka-server-start.sh "$LAB/server-zk.properties" \
    > "$LAB/kafka-zk.log" 2>&1 &
echo $! > "$LAB/kafka.pid"
echo "Kafka (ZK mode) starting (pid $(cat "$LAB/kafka.pid")). Waiting for 9092..."
for i in $(seq 1 90); do
    if (echo > /dev/tcp/127.0.0.1/9092) 2>/dev/null; then
        echo "Kafka is up."
        exit 0
    fi
    sleep 2
done
echo "Kafka did not come up in 180 s - see $LAB/kafka-zk.log"
exit 1
