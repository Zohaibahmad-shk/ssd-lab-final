# Security notes — CYC386 Assignment 4

Campus Event Monitoring System prototype. All of this was run on one
machine (the lab), with dummy data only. Nothing was exposed to the
internet.

## 1. Risks in the default / lab setup

| Service | Default risk in this lab |
| --- | --- |
| Kafka 3.8.0 (KRaft) | PLAINTEXT listeners, no authentication and no ACLs. Anyone who can reach port 9092 can publish to or read from any topic, and can create or delete topics. |
| Pulsar 3.3.2 (standalone) | Authentication is disabled by default (`Authentication is disabled` in the broker log). Anyone who can reach port 6650 can publish, subscribe and run admin commands. |
| Redis 8.12.2 | By default Redis has no password and, if it binds to 0.0.0.0, anyone on the network can read or overwrite every key. |
| All three | A single node each, so there is no replication. If the machine stops, the data is only as safe as the local disk (Redis AOF, Kafka log, Pulsar BookKeeper). |

## 2. Controls applied in this lab

1. **Network isolation / localhost-only binds.** Every service listens on
   127.0.0.1 only, and the Docker Compose file puts them on an internal
   network (`internal: true`) with only 127.0.0.1 port mappings. Verified
   with `ss -tlnp` (evidence/11-security.txt): Kafka 127.0.0.1:9092,
   Pulsar 127.0.0.1:6650 and 127.0.0.1:8080, Redis 127.0.0.1:6379.
   No service is reachable from another machine.
2. **Redis authentication.** Redis is started with
   `--requirepass "$REDIS_PASSWORD"` taken from the `.env` file.
   Tested (evidence/01-redis-start.txt): no password gives NOAUTH,
   a wrong password gives WRONGPASS, the correct password gives PONG.
   `protected-mode yes` is also set.
3. **Secrets are never in a submitted file.** The password lives only in
   `lab/.env` (mode 600), which is not part of the submission. The
   submitted configs use `${REDIS_PASSWORD}` and the `.env.example`
   file carries a placeholder. A grep of the submitted files finds no
   real password (evidence/11-security.txt).
4. **Least privilege.** The services run as the normal lab user, not as
   root, and each one only gets the access it needs: the consumers only
   read their topic and write to the Redis keys for their own events;
   there is one Redis password for the whole prototype, and the admin
   tools are only run by hand on the same machine.
5. **Input validation (allow-list + size limit).** `src/events.py`
   rejects any event whose `event_type` or `status` is not on the
   allow-list, any event with a missing or empty field, and any payload
   over 4 KB. Tested (evidence/11-security.txt): a bad event_type,
   a bad status and a missing timestamp are all rejected; a valid
   event is accepted. The consumers never store an invalid event.
6. **Duplicate handling.** Kafka and Pulsar both deliver a message at
   least once, so a consumer can see the same event twice (after a
   restart, or after an unacknowledged redelivery). Each consumer
   records the event_id in Redis with SETNX (only set if not already
   there, 1 hour expiry) and stores the event only when that succeeds.
   Tested: re-publishing EVT-001 is skipped, and Redis stays at
   12 distinct Kafka events (evidence/05-kafka-duplicate.txt).

## 3. What the lab does NOT do (limitations, stated plainly)

- **No TLS.** Kafka runs PLAINTEXT and Pulsar runs without TLS in this
  lab, because it is a single-machine prototype. A real deployment
  must use SASL_SSL (SCRAM) for Kafka with ACLs, and TLS + JWT
  authentication for Pulsar.
- **No Pulsar authentication in the lab.** The standalone broker has
  authentication disabled. That is acceptable only because it binds
  to 127.0.0.1 and the machine is not reachable from outside.
- **No ACLs.** Kafka has no authorisation rules in the lab. In
  production, each producer and consumer would get its own SCRAM
  user and an ACL that allows only its own topic.
- **Single node, no replication.** Replication factor is 1 for Kafka
  and Pulsar keeps one copy. A disk failure would lose the history.
  The Final Lab Project (see report, Task 6) needs at least 3 brokers
  / bookies with replication.
- **No DoS testing was done.** The assignment forbids it, and none was
  attempted. The only reliability test was stopping and restarting a
  consumer (evidence/04-kafka-consumer-restart.txt).

## 4. Two more controls for the Final Lab Project (Task 6)

1. **Encrypt secrets at rest and rotate them.** Move the Redis password
   (and the Kafka SCRAM / Pulsar JWT secrets) out of plain `.env` files
   into a secret manager or an encrypted store, and rotate them on a
   schedule. The plaintext admin passwords found in an earlier project
   are an example of what not to do.
2. **Audit logging and alerting.** Send the broker and Redis audit logs
   to the SIEM (QRadar in the Final Lab Project) and alert on failed
   logins, topic creation/deletion and ACL changes, so an attacker
   probing the brokers is seen instead of silent.

## 5. Lab-machine note (JVM IPv6 loopback)

On the lab machine, a Java process connecting to 127.0.0.1 can be answered
by the local IPv6 overlay instead of the broker, and the reply is read as a
message length. A Java client reading that reply as a length prefix gets
1836413797 and Kafka dies with an OutOfMemoryError while allocating a
~1.7 GB buffer. The fix is `-Djava.net.preferIPv4Stack=true` on every JVM
(Kafka, Pulsar, tools). It is already set in
`deployment/docker-compose.yml` and in the lab start scripts. See README.md.
