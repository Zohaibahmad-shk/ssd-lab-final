#!/usr/bin/env python3
"""Monitoring view: read the latest campus status from Redis.

Shows the campus:status hash (one field per source, always the newest event),
the TTL left on each last-seen heartbeat key, and the total number of
distinct events processed. Run any time after the consumers have run.

Usage:
    python3 monitor.py
"""
import json
import os
import sys

import redis


def main():
    r = redis.Redis(host=os.environ.get("REDIS_HOST", "127.0.0.1"), port=6379,
                    password=os.environ.get("REDIS_PASSWORD"),
                    decode_responses=True)
    status = r.hgetall("campus:status")
    if not status:
        print("campus:status is empty - no events have been consumed yet")
        return 1
    print("Campus Event Monitoring - latest status per source")
    print("%-14s %-20s %-20s %s" % ("source", "event_type", "status", "event_id / time"))
    print("-" * 84)
    for source in sorted(status):
        event = json.loads(status[source])
        ttl = r.ttl("campus:last-seen:%s" % source)
        print("%-14s %-20s %-20s %s %s  (heartbeat TTL %ss)"
              % (source, event["event_type"], event["status"],
                 event["event_id"], event["timestamp"][:19], ttl))
    print("-" * 84)
    print("sources tracked: %d | distinct events processed: %d"
          % (len(status), len(r.keys("campus:seen:*"))))
    print("Note: Redis holds only the LATEST status. Full history lives in the")
    print("Kafka/Pulsar topics, which keep every event until retention expires.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
