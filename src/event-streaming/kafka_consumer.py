#!/usr/bin/env python3
"""Kafka consumer for the Campus Event Monitoring System.

Consumer group: campus-monitor. Reads topic `campus-events`, validates each
event, and updates Redis:
  * duplicate check: SETNX campus:seen:<event_id> (1 hour expiry). A repeat
    delivery of the same event_id is logged and skipped, so processing is
    idempotent even though Kafka delivery is at-least-once.
  * latest status: HSET campus:status <source> <event JSON>
  * heartbeat: SET campus:last-seen:<source> <timestamp> EX 300 (TTL demo)
The offset is committed only after the Redis write succeeds.

Usage:
    python3 kafka_consumer.py [--max N] [--group NAME]
"""
import argparse
import json
import os
import sys

from kafka import KafkaConsumer
from kafka.serializer import Deserializer


class JsonDeserializer(Deserializer):
    def deserialize(self, topic, data):
        return json.loads(data.decode("utf-8"))


class StrDeserializer(Deserializer):
    def deserialize(self, topic, data):
        return data.decode("utf-8") if data else None

sys.path.insert(0, __file__.rsplit("/", 1)[0])
from events import validate_event

BOOTSTRAP = os.environ.get("KAFKA_BOOTSTRAP", "127.0.0.1:9092")
TOPIC = "campus-events"


def get_redis():
    import redis
    return redis.Redis(host=os.environ.get("REDIS_HOST", "127.0.0.1"), port=6379,
                       password=os.environ.get("REDIS_PASSWORD"),
                       decode_responses=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--max", type=int, default=0, help="stop after N messages (0 = run forever)")
    parser.add_argument("--group", default="campus-monitor", help="consumer group id")
    parser.add_argument("--delay", type=float, default=0,
                        help="seconds to sleep after each message (for the restart test)")
    args = parser.parse_args()

    r = get_redis()
    r.ping()
    consumer = KafkaConsumer(
        TOPIC,
        bootstrap_servers=BOOTSTRAP,
        group_id=args.group,
        auto_offset_reset="earliest",
        enable_auto_commit=False,
        value_deserializer=JsonDeserializer(),
        key_deserializer=StrDeserializer(),
    )
    print("consumer started: group=%s topic=%s (Ctrl-C to stop)" % (args.group, TOPIC))
    seen = processed = duplicates = invalid = 0
    try:
        for msg in consumer:
            seen += 1
            event = msg.value
            ok, reason = validate_event(event)
            if not ok:
                invalid += 1
                print("INVALID %s: %s" % (event.get("event_id", "?"), reason))
                consumer.commit()
                continue
            # Idempotency: skip an event_id we have already processed.
            if not r.set("campus:seen:%s" % event["event_id"], "1", nx=True, ex=3600):
                duplicates += 1
                print("DUPLICATE %s skipped (already processed)" % event["event_id"])
                consumer.commit()
            else:
                r.hset("campus:status", event["source"], json.dumps(event))
                r.set("campus:last-seen:%s" % event["source"], event["timestamp"], ex=300)
                processed += 1
                print("stored  %s source=%-14s status=%-20s partition=%d offset=%d"
                      % (event["event_id"], event["source"], event["status"],
                         msg.partition, msg.offset))
                consumer.commit()
            if args.max and seen >= args.max:
                break
            if args.delay:
                import time
                time.sleep(args.delay)
    except KeyboardInterrupt:
        print("\nstopped by user")
    finally:
        consumer.close()
    print("summary: received=%d stored=%d duplicates skipped=%d invalid=%d"
          % (seen, processed, duplicates, invalid))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
