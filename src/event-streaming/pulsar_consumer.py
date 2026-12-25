#!/usr/bin/env python3
"""Pulsar consumer for the Campus Event Monitoring System.

Subscription: campus-monitor-shared, type Shared. Every message is
acknowledged only after its Redis write succeeds. Unacknowledged messages
are redelivered by the broker, which is what --mode redelivery demonstrates:
receive one message, close without acknowledging, subscribe again, and the
same message comes back.

Usage:
    python3 pulsar_consumer.py [--max N]           # normal run, ack each message
    python3 pulsar_consumer.py --mode redelivery  # ack / redelivery demonstration
"""
import argparse
import json
import os
import sys

import pulsar

sys.path.insert(0, __file__.rsplit("/", 1)[0])
from events import validate_event

SERVICE_URL = os.environ.get("PULSAR_SERVICE_URL", "pulsar://127.0.0.1:6650")
TOPIC = "persistent://public/default/campus-events"
SUBSCRIPTION = "campus-monitor-shared"


def get_redis():
    import redis
    return redis.Redis(host=os.environ.get("REDIS_HOST", "127.0.0.1"), port=6379,
                       password=os.environ.get("REDIS_PASSWORD"),
                       decode_responses=True)


def store(r, event):
    """Validate, de-duplicate and store one event. Returns 'stored' or 'duplicate'/'invalid'."""
    ok, reason = validate_event(event)
    if not ok:
        print("INVALID %s: %s" % (event.get("event_id", "?"), reason))
        return "invalid"
    if not r.set("campus:seen:%s" % event["event_id"], "1", nx=True, ex=3600):
        print("DUPLICATE %s skipped (already processed)" % event["event_id"])
        return "duplicate"
    r.hset("campus:status", event["source"], json.dumps(event))
    r.set("campus:last-seen:%s" % event["source"], event["timestamp"], ex=300)
    print("stored  %s source=%-14s status=%-20s"
          % (event["event_id"], event["source"], event["status"]))
    return "stored"


def run_consumer(client, r, max_msgs):
    consumer = client.subscribe(TOPIC, SUBSCRIPTION,
                                consumer_type=pulsar.ConsumerType.Shared,
                                initial_position=pulsar.InitialPosition.Earliest)
    stored = duplicates = invalid = 0
    try:
        while max_msgs == 0 or (stored + duplicates + invalid) < max_msgs:
            msg = consumer.receive(timeout_millis=15000)
            event = json.loads(msg.data().decode("utf-8"))
            result = store(r, event)
            if result == "stored":
                stored += 1
            elif result == "duplicate":
                duplicates += 1
            else:
                invalid += 1
            consumer.acknowledge(msg)  # ack only after the Redis write
    except Exception as e:  # noqa: BLE001 - receive() times out when the topic is empty
        print("receive timed out (no more messages): %s" % e)
    finally:
        consumer.close()
    return stored, duplicates, invalid


def redelivery_demo(client, r):
    """Receive one message, do NOT ack, close, subscribe again: it is redelivered."""
    # A separate subscription so the demo starts from the beginning of the
    # topic even though the main subscription already consumed everything.
    demo_sub = "campus-monitor-redelivery"
    print("step 1: receive one message and close WITHOUT acknowledging it")
    consumer = client.subscribe(TOPIC, demo_sub,
                                consumer_type=pulsar.ConsumerType.Shared,
                                initial_position=pulsar.InitialPosition.Earliest)
    msg = consumer.receive(timeout_millis=15000)
    event = json.loads(msg.data().decode("utf-8"))
    print("received %s (message id %s) - not acknowledged, closing consumer"
          % (event["event_id"], msg.message_id()))
    consumer.close()
    print("step 2: subscribe again - the broker redelivers the unacknowledged message")
    consumer = client.subscribe(TOPIC, demo_sub,
                                consumer_type=pulsar.ConsumerType.Shared,
                                initial_position=pulsar.InitialPosition.Earliest)
    msg2 = consumer.receive(timeout_millis=15000)
    event2 = json.loads(msg2.data().decode("utf-8"))
    print("redelivered %s (message id %s) - same event, now acknowledging it"
          % (event2["event_id"], msg2.message_id()))
    store(r, event2)
    consumer.acknowledge(msg2)
    consumer.close()
    print("redelivery demo done: unacknowledged messages are NOT lost, they come back")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--max", type=int, default=0, help="stop after N messages (0 = until timeout)")
    parser.add_argument("--mode", choices=["normal", "redelivery"], default="normal")
    args = parser.parse_args()

    r = get_redis()
    r.ping()
    client = pulsar.Client(SERVICE_URL)
    print("consumer started: subscription=%s (Shared) topic=%s"
          % (SUBSCRIPTION, TOPIC))
    if args.mode == "redelivery":
        redelivery_demo(client, r)
    else:
        stored, duplicates, invalid = run_consumer(client, r, args.max)
        print("summary: stored=%d duplicates skipped=%d invalid=%d"
              % (stored, duplicates, invalid))
    client.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
