#!/usr/bin/env python3
"""Kafka producer for the Campus Event Monitoring System.

Publishes the 12 structured events from events.py to topic `campus-events`.
The message key is the event source, so all events from one source land in
the same partition (ordering is kept per source, not across partitions).

Usage:
    python3 kafka_producer.py                # publish all 12 events
    python3 kafka_producer.py --repeat EVT-001
                                             # publish one event again (duplicate test)
"""
import argparse
import json
import os
import sys
from datetime import datetime, timezone

from kafka import KafkaProducer
from kafka.serializer import Serializer


class JsonSerializer(Serializer):
    def serialize(self, topic, data):
        return json.dumps(data).encode("utf-8")


class StrSerializer(Serializer):
    def serialize(self, topic, data):
        return data.encode("utf-8")

sys.path.insert(0, __file__.rsplit("/", 1)[0])
from events import KAFKA_EVENTS

BOOTSTRAP = os.environ.get("KAFKA_BOOTSTRAP", "127.0.0.1:9092")
TOPIC = "campus-events"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--repeat", help="re-publish a single event_id (duplicate test)")
    args = parser.parse_args()

    if args.repeat:
        events = [e for e in KAFKA_EVENTS if e["event_id"] == args.repeat]
        if not events:
            print("unknown event_id:", args.repeat)
            return 1
    else:
        events = KAFKA_EVENTS

    producer = KafkaProducer(
        bootstrap_servers=BOOTSTRAP,
        value_serializer=JsonSerializer(),
        key_serializer=StrSerializer(),
        acks="all",
    )
    for event in events:
        event = dict(event)
        event["timestamp"] = datetime.now(timezone.utc).isoformat()
        future = producer.send(TOPIC, key=event["source"], value=event)
        record = future.get(timeout=10)
        print("sent %s source=%-14s type=%-20s status=%-20s partition=%d offset=%d"
              % (event["event_id"], event["source"], event["event_type"],
                 event["status"], record.partition, record.offset))
    producer.flush()
    producer.close()
    print("done: %d event(s) published to topic %s" % (len(events), TOPIC))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
