#!/usr/bin/env python3
"""Pulsar producer for the Campus Event Monitoring System.

Publishes the 10 structured events from events.py to
persistent://public/default/campus-events. The message key is the event
source (Key_Shared routing keeps one source on one consumer).

Usage:
    python3 pulsar_producer.py
"""
import json
import os
import sys
from datetime import datetime, timezone

import pulsar

sys.path.insert(0, __file__.rsplit("/", 1)[0])
from events import PULSAR_EVENTS

SERVICE_URL = os.environ.get("PULSAR_SERVICE_URL", "pulsar://127.0.0.1:6650")
TOPIC = "persistent://public/default/campus-events"


def main():
    client = pulsar.Client(SERVICE_URL)
    producer = client.create_producer(TOPIC)
    for event in PULSAR_EVENTS:
        event = dict(event)
        event["timestamp"] = datetime.now(timezone.utc).isoformat()
        msg_id = producer.send(json.dumps(event).encode("utf-8"),
                               partition_key=event["source"])
        print("sent %s source=%-14s type=%-20s status=%-20s msg-id=%s"
              % (event["event_id"], event["source"], event["event_type"],
                 event["status"], msg_id))
    producer.close()
    client.close()
    print("done: %d event(s) published to topic %s" % (len(PULSAR_EVENTS), TOPIC))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
