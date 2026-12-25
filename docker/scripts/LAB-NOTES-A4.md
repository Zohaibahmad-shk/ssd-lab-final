# Team (confirmed by Zohaib, Dec 19 ~00:41 PKT)
# - Zohaib Ahmad Tariq — FA23-BCT-054
# - Muhammad Naeem — FA23-BCT-027
# No third member. Do not invent one.
# Report title page lists exactly these two.

# Lab constraints (this sandbox VM)
# - No Docker. Fallback: local binaries (Kafka KRaft, Pulsar standalone, redis-server),
#   all bound to 127.0.0.1, dummy data only.
# - Very little free RAM (~250 MB available). Run services ONE AT A TIME with
#   minimal JVM heaps. Stop each service before starting the next.
#   Kafka: KAFKA_HEAP_OPTS="-Xmx256M -Xms128M"
#   Pulsar: PULSAR_MEM="-Xms256m -Xmx512m -XX:MaxDirectMemorySize=128m"
# - Redis password lives in lab/.env (NOT in the ZIP).

# Corrections from Zohaib (Dec 19 ~00:55-00:57 PKT)
# - NO viva points, viva Q&A, exam-prep sections or any self-added extras
#   in the report. Only what the brief asks: Tasks 1-6 + required deliverables.
# - Zohaib back ~06:00-07:00 PKT to check. Deadline Dec 22, 11:59 PM PKT.
#   Quality and verification first: check report page by page, all evidence
#   real, names/reg numbers correct, ZIP complete and re-runnable.

# ROOT CAUSE FOUND (Dec 19 ~01:10 PKT) - JVM IPv6 loopback interception
# A Java process connecting to 127.0.0.1 gets its socket routed via the
# sandbox IPv6 overlay (local addr fd8b:4f84:7d32:99::2) and the connection
# is intercepted: the first bytes read are "muse: Ot..." (an error message),
# i.e. 0x6D757365 = 1836413797 as a length prefix. That is why Kafka KRaft
# died with OutOfMemoryError in NetworkReceive (humongous allocation, heap
# nearly empty) and why the ZK client reported "Packet len 1836413797".
# Python clients are unaffected (they use IPv4 loopback directly).
# FIX: -Djava.net.preferIPv4Stack=true on every JVM (Kafka, Pulsar, tools).
# Verified with a Java socket test: without the flag length reads 1836413797,
# with it the length reads correctly (15) and the payload arrives intact.

# COMPLETED (Dec 19 ~01:30 PKT)
# All 6 tasks executed for real. Report is 8 pages (max 10), no viva section.
# ZIP: ~/workspace/your_files/CYC386_Assignment4_Kafka_Pulsar_Redis_Zohaib_Ahmad_Tariq_FA23-BCT-054.zip (32 files, 445 KB, integrity OK).
# Kafka 12 events (3 partitions), Pulsar 10 events (Shared sub, Earliest),
# Redis 10 sources / 22 distinct events, restart test + duplicate test + redelivery demo all pass.
# Services stopped after delivery. Lab dir kept (binaries + data) for re-runs; NOT in the ZIP.
