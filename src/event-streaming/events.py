"""Shared campus event catalog and validation.

Campus Event Monitoring System (CYC386 Assignment 4).
Dummy data only, for the local lab. No real personal data.
"""

import json

# Allow-list of event types and statuses. Anything outside these lists is
# rejected by the consumers before it can reach Redis (input-validation control).
ALLOWED_EVENT_TYPES = {"classroom_occupancy", "lab_equipment", "maintenance_request"}
ALLOWED_STATUSES = {
    "occupied", "vacant", "online", "offline",
    "maintenance_required", "open", "in_progress", "resolved",
}
MAX_PAYLOAD_BYTES = 4096  # size limit: oversized payloads are rejected

# Kafka demo events (12). The producer stamps each one with a timestamp
# at publish time, so the same script can be re-run for fresh evidence.
KAFKA_EVENTS = [
    {"event_id": "EVT-001", "source": "room-CS-101",  "event_type": "classroom_occupancy", "status": "occupied"},
    {"event_id": "EVT-002", "source": "room-CS-102",  "event_type": "classroom_occupancy", "status": "vacant"},
    {"event_id": "EVT-003", "source": "lab-NET-01",   "event_type": "lab_equipment",       "status": "online"},
    {"event_id": "EVT-004", "source": "lab-NET-01",   "event_type": "lab_equipment",       "status": "maintenance_required"},
    {"event_id": "EVT-005", "source": "maint-REQ-441", "event_type": "maintenance_request", "status": "open"},
    {"event_id": "EVT-006", "source": "room-EE-201",  "event_type": "classroom_occupancy", "status": "occupied"},
    {"event_id": "EVT-007", "source": "lab-DB-02",    "event_type": "lab_equipment",       "status": "offline"},
    {"event_id": "EVT-008", "source": "room-CS-103",  "event_type": "classroom_occupancy", "status": "occupied"},
    {"event_id": "EVT-009", "source": "maint-REQ-442", "event_type": "maintenance_request", "status": "in_progress"},
    {"event_id": "EVT-010", "source": "lab-AI-03",    "event_type": "lab_equipment",       "status": "online"},
    {"event_id": "EVT-011", "source": "room-ME-105",  "event_type": "classroom_occupancy", "status": "vacant"},
    {"event_id": "EVT-012", "source": "maint-REQ-441", "event_type": "maintenance_request", "status": "resolved"},
]

# Pulsar demo events (10). Same sources as the Kafka set, new event ids and
# newer statuses, so both brokers feed one common Redis status view.
PULSAR_EVENTS = [
    {"event_id": "EVT-101", "source": "room-CS-101",  "event_type": "classroom_occupancy", "status": "vacant"},
    {"event_id": "EVT-102", "source": "lab-NET-01",   "event_type": "lab_equipment",       "status": "online"},
    {"event_id": "EVT-103", "source": "maint-REQ-441", "event_type": "maintenance_request", "status": "resolved"},
    {"event_id": "EVT-104", "source": "room-EE-201",  "event_type": "classroom_occupancy", "status": "vacant"},
    {"event_id": "EVT-105", "source": "lab-DB-02",    "event_type": "lab_equipment",       "status": "online"},
    {"event_id": "EVT-106", "source": "room-CS-103",  "event_type": "classroom_occupancy", "status": "vacant"},
    {"event_id": "EVT-107", "source": "maint-REQ-442", "event_type": "maintenance_request", "status": "resolved"},
    {"event_id": "EVT-108", "source": "lab-AI-03",    "event_type": "lab_equipment",       "status": "maintenance_required"},
    {"event_id": "EVT-109", "source": "room-ME-105",  "event_type": "classroom_occupancy", "status": "occupied"},
    {"event_id": "EVT-110", "source": "room-CS-102",  "event_type": "classroom_occupancy", "status": "occupied"},
]


def validate_event(event):
    """Check one decoded event. Returns (True, '') or (False, reason)."""
    if not isinstance(event, dict):
        return False, "not a JSON object"
    raw = json.dumps(event)
    if len(raw.encode("utf-8")) > MAX_PAYLOAD_BYTES:
        return False, "payload larger than %d bytes" % MAX_PAYLOAD_BYTES
    for field in ("event_id", "source", "event_type", "timestamp", "status"):
        if field not in event or not str(event[field]).strip():
            return False, "missing or empty field: %s" % field
    if event["event_type"] not in ALLOWED_EVENT_TYPES:
        return False, "event_type not in allow-list: %s" % event["event_type"]
    if event["status"] not in ALLOWED_STATUSES:
        return False, "status not in allow-list: %s" % event["status"]
    return True, ""
