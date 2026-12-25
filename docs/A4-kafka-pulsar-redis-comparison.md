# Comparison table — Kafka vs Pulsar vs Redis

Campus Event Monitoring System, CYC386 Assignment 4 (Task 1).

|  | Apache Kafka | Apache Pulsar | Redis |
| --- | --- | --- | --- |
| Purpose | Durable event streaming and log storage | Durable messaging with flexible subscriptions | Fast in-memory data store for latest state |
| Data model | Append-only log, split into partitions; a record has a key, a value and an offset | Append-only log (ledger) split into topics and partitions; a message has a message id | Key-value store: strings, hashes, sets, sorted sets |
| Retention | Keeps every record for a set time or size (log retention); a consumer can re-read old records | Keeps every message for a set time or size (retention + backlog); a subscription keeps its own position | Data lives only until it is deleted or its TTL expires; no history is kept by default |
| Consumer model | Consumer groups; each partition goes to one member of a group; offset is committed per partition | Subscriptions: Exclusive, Shared, Key_Shared, Failover; each subscription tracks its own position and acks | No consumer model; clients read and write keys directly (GET, HGETALL) |
| Use case here | Main event stream: every campus event is written once and kept, so the history can be replayed | Second event stream: same events, with per-subscription acks and redelivery when a consumer fails | Latest status per source (Hash `campus:status`) and the monitoring view, which only needs the newest value |

## Short version

- Kafka is the durable record: if you need the history, use Kafka.
- Pulsar is the flexible messenger: if you need several independent
  subscribers, each with its own position and acks, use Pulsar.
- Redis is the fast lookup: if you only need the latest value, use Redis.
  It is not a replacement for the brokers, because it does not keep
  history (see report, Task 4).
