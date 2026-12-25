# CYC386 Assignment 4 — Secure Event Streaming and In-Memory Data Services

Campus Event Monitoring System prototype: campus services (classroom sensors,
lab equipment, maintenance app) publish events to Apache Kafka and Apache
Pulsar; consumers validate the events, de-duplicate them, and keep the latest
status per source in Redis. A monitoring view reads the latest status from
Redis only.

Team: Zohaib Ahmad Tariq (FA23-BCT-054), Muhammad Naeem (FA23-BCT-027)
Course: CYC386 Secure Software Design & Development, Fall 2026
Instructor: Engr. Muhammad Ahmad Nawaz

## What is in this package

- `report.pdf` — the assignment report (Tasks 1–6, max 10 pages).
- `architecture/` — architecture and data-flow diagram.
- `src/` — Python producers, consumers, Redis integration and monitoring view.
- `deployment/` — Docker Compose file and service configuration files.
- `evidence/` — terminal outputs and logs from the lab runs.
- `security-notes.md` — controls applied, limitations, credential handling.
- `README.md` — this file.

## Prerequisites

- Python 3.10+ and `pip`
- Java 17 (only for the local-binary run of Kafka/Pulsar)
- Docker Engine + Docker Compose (only for the Compose run)
- About 1 GB free disk for the Kafka/Pulsar distributions (local-binary run)

Install the Python clients:

```
python3 -m venv venv
source venv/bin/activate
pip install kafka-python pulsar-client redis
```

## How to run (recommended: Docker Compose)

1. Copy the example environment file and set a Redis password:
   ```
   cp deployment/.env.example deployment/.env
   # edit deployment/.env and set REDIS_PASSWORD
   ```
2. Start the services (all ports are published on 127.0.0.1 only):
   ```
   docker compose -f deployment/docker-compose.yml up -d
   ```
3. Create the Kafka topic (3 partitions):
   ```
   docker exec campus-kafka /opt/kafka/bin/kafka-topics.sh --create \
       --bootstrap-server 127.0.0.1:9092 --topic campus-events \
       --partitions 3 --replication-factor 1
   ```
4. Kafka demo (12 events, then consume them into Redis):
   ```
   export REDIS_PASSWORD=<the password from deployment/.env>
   python3 src/kafka_producer.py
   python3 src/kafka_consumer.py --max 12
   ```
5. Pulsar demo (10 events, then consume them into Redis):
   ```
   python3 src/pulsar_producer.py
   python3 src/pulsar_consumer.py --max 10
   ```
6. Show the latest status:
   ```
   python3 src/monitor.py
   ```
7. Redis checks (TTL demo):
   ```
   redis-cli -a "$REDIS_PASSWORD" HGETALL campus:status
   redis-cli -a "$REDIS_PASSWORD" TTL campus:last-seen:room-CS-101
   ```

## How the lab was actually run (local binaries)

Docker was not available on the lab machine used for this submission, so the
same topology was run with local binaries, all bound to 127.0.0.1:

```
cd lab
./start-redis.sh    # redis-server, requirepass from lab/.env
./start-kafka.sh    # Kafka 3.8.0, KRaft mode, 3 partitions
./start-pulsar.sh   # Pulsar 3.3.2 standalone
# ... run the src/ scripts exactly as in steps 4-7 above ...
./stop-all.sh       # stop every service when done
```

The `lab/` scripts and the downloaded distributions are not part of the
submission; the evidence in `evidence/` is the record of those runs.

## Reliability and duplicate tests (Task 5)

- Consumer restart: publish 12 events, start the Kafka consumer with a
  1-second delay per message (`--max 12 --delay 1`), stop it after 5 seconds
  (5 events stored, 4 sources in Redis), restart it with `--max 7` (the 7
  remaining events). It resumes from its committed offset, stores the other
  7, and the group lag ends at 0 with all 12 events in Redis. Full output
  is in `evidence/04-kafka-consumer-restart.txt`.
- Duplicate delivery: publish EVT-001 a second time
  (`python3 src/kafka_producer.py --repeat EVT-001`). The consumer sees the
  same event_id, the Redis SETNX check finds it already processed, and the
  event is skipped instead of being stored twice. See
  `evidence/05-kafka-duplicate.txt`.
- Pulsar redelivery: `python3 src/pulsar_consumer.py --mode redelivery`
  receives one message, closes without acknowledging it, subscribes again,
  and the broker delivers the same message again. See
  `evidence/09-pulsar-redelivery.txt`.

## Lab-machine note (JVM IPv6 loopback)

On the lab machine used for this submission, a Java process connecting to
127.0.0.1 can be answered by the local IPv6 overlay instead of the broker,
and the reply is read as a message length. A Java client reading that reply
as a length prefix gets 1836413797 and Kafka dies with an OutOfMemoryError
while allocating a ~1.7 GB buffer. Python clients are not affected (they use
the IPv4 loopback directly).

The fix is one JVM flag, applied to Kafka, Pulsar and the Kafka tools:

```
-Djava.net.preferIPv4Stack=true
```

It is set in `deployment/docker-compose.yml` (KAFKA_OPTS / PULSAR_EXTRA_OPTS)
and in the lab start scripts. On a normal machine the flag is harmless and
changes nothing, so it is kept in the submitted configuration.

## Cleanup

```
docker compose -f deployment/docker-compose.yml down -v   # Compose run
# or
lab/stop-all.sh                                            # local-binary run
```

Remove the containers/volumes and the lab data directories when finished.
Never commit the `.env` file or any password. All event data in this
prototype is dummy data; no real personal data is used anywhere.
