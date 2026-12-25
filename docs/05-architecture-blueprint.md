# Architecture Blueprint — Secure Cloud-Native DevSecOps Platform

**Project:** End-to-End Secure Cloud-Native DevSecOps Platform (CYC386 Lab Final)
**Course:** CYC386 Secure Software Design & Development, Fall 2026
**Instructor:** Engr. Muhammad Ahmad Nawaz
**Team:** Zohaib Ahmad Tariq (FA23-BCT-054, Lead Developer) + Muhammad Naeem (FA23-BCT-027, Security Analyst)
**Status:** Phase 2 deliverable (brief §6 Phase 2; rubric §7: Secure Design & Architecture + Frameworks, 15%)
**Date:** 23 December 2026

## 0. How to read this document

This blueprint is the design for the system defined in `01-SRD-DRAFT.md`
and threatened in `02-threat-model-STRIDE-DRAFT.md`. It covers two
applications that share one platform:

1. **Campus Event Monitoring System** (Assignment 4) — campus services
   publish events to Apache Kafka and Apache Pulsar; consumers validate
   them, de-duplicate them, and keep the latest status per source in
   Redis; a monitoring view reads Redis only.
2. **Web-based binary exploit service** (Assignment 3) — a Flask wrapper
   that passes web input to a C helper binary. The vulnerable build is
   the red-team target; the hardened build is the blue-team fix. It is
   the deliberate weak point of the platform, isolated so an exploit of
   it cannot reach the event pipeline.

**What is design and what is real.** The A3 and A4 systems were run for
real on a lab machine with local binaries (see `reports/evidence-a3/` and
`reports/evidence-a4/`). The Docker Compose topology and the hardened
Dockerfile were designed but **never executed** — Docker was not available
on the lab machine. The Kubernetes design in §7, the Zero Trust controls
in §4, the broker authentication in §8, and the Vault/Terraform work in
Phase 5 are **design only** at this point. Nothing in this document claims
a run that did not happen.

**Diagrams.** Every diagram is given twice: once as a Mermaid code block
and once as plain ASCII. The Mermaid blocks render in GitHub, VS Code
(Mermaid extension) and the final report. The ASCII versions are the
fallback — readable in any text viewer and in print. No diagram image
was rendered for this document: neither the Mermaid CLI (`mmdc`) nor
Graphviz (`dot`) is installed on this machine. Rendering the Mermaid
blocks to PNG is a laptop step (see §10.4).

**Note on the A4 architecture diagram.** `docs/A4-architecture-diagram.png`
exists from Assignment 4. It could not be viewed from this machine, so it
is not described or relied on here. The diagrams below are the
authoritative text representation of the same architecture, extended for
the Final Lab Project.

**Deployment target (fixed assumption).** The student's own laptop in WSL
Ubuntu, running Minikube. CI is GitHub Actions. All runs are
localhost-only, dummy data only. QRadar is documented-as-design only —
no access exists, and no deployment is claimed.

---

## 1. System context (C4 level 1)

### 1.1 Mermaid — C4 Context

```mermaid
C4Context
    title System Context - Campus Event Monitoring Platform

    Person(student, "Student / Operator", "Runs the demo, operates the platform on the laptop")
    Person(redteam, "Red Team", "Attacks the greet service and probes the brokers during the demo")
    Person(blueteam, "Blue Team", "Defends, monitors, responds to red-team activity")

    System(platform, "Campus Event Monitoring Platform", "Event-driven monitoring + hardened web service, Docker/Kubernetes, localhost-only")

    System_Ext(campus, "Campus Services", "Classroom sensors, lab equipment, maintenance app (simulated producers, dummy data)")
    System_Ext(ci, "GitHub Actions CI", "Builds, scans and tests on every push")
    System_Ext(vault, "HashiCorp Vault (Phase 5)", "Secrets: Redis password, Kafka SCRAM, Pulsar JWT keys - design only")
    System_Ext(qradar, "IBM QRadar (design only)", "SIEM: receives audit logs and Falco alerts - no access exists")

    Rel(campus, platform, "Publishes campus events (Kafka / Pulsar)")
    Rel(student, platform, "Views latest status, runs the demo")
    Rel(redteam, platform, "Sends exploit input to the greet service")
    Rel(blueteam, platform, "Watches dashboards and alerts")
    Rel(platform, ci, "Image and code pushed for build/scan")
    Rel(platform, vault, "Reads secrets at runtime (Phase 5, design only)")
    Rel(platform, qradar, "Forwards audit logs and alerts (design only)")
```

### 1.2 ASCII — C4 Context

```
                          +---------------------------+
                          |  Campus Services          |
                          |  (simulated producers:    |
                          |   sensors, lab equipment, |
                          |   maintenance app)        |
                          +-------------+-------------+
                                        | publishes events
                                        v
   +----------------+     +-------------------------------+
   | Red Team       |---->|                               |
   | (exploit input |     |  CAMPUS EVENT MONITORING      |
   |  to greet svc) |     |  PLATFORM                     |
   +----------------+     |  Kafka + Pulsar + Redis       |
                          |  Flask greet service (A3)     |
   +----------------+     |  Docker / Minikube,           |
   | Blue Team      |---->|  localhost-only               |
   | (monitors,     |     |                               |
   |  responds)     |     +-------------------------------+
   +----------------+        |            |           |
                             |            |           |
                +------------+   +--------+----+  +---+-----------+
                | GitHub     |   | HashiCorp |  | IBM QRadar    |
                | Actions CI |   | Vault     |  | (SIEM, design |
                | (build/    |   | (secrets, |  |  only - no    |
                |  scan)     |   | Phase 5)  |  |  access)      |
                +------------+   +-----------+  +---------------+
```

### 1.3 Context notes

- The platform has **no external users and no internet exposure**.
  Everything binds to 127.0.0.1 (Docker) or to ClusterIP / localhost-only
  NodePort (Minikube). The only "outside" actors are the student, the
  red/blue teams at the demo table, and the CI and Vault/QRadar systems
  that are part of the project itself.
- Campus services are **simulated** by the Python producers in
  `src/event-streaming/` (`kafka_producer.py`, `pulsar_producer.py`).
  They send dummy events only; no real sensor or personal data exists.

---

## 2. Containers (C4 level 2)

### 2.1 Mermaid — C4 Container

```mermaid
C4Container
    title Container Diagram - Campus Event Monitoring Platform

    Person(student, "Student / Operator", "Runs the demo, views status")
    Person(redteam, "Red Team", "Attacks the greet service")

    System_Boundary(platform, "Platform (Minikube, namespace campus-events)") {
        Container(greet, "Greet Service", "Python Flask + C helper binary", "Web entry point. Vulnerable build = red-team target; hardened build = blue-team fix.")
        Container(kafka_prod, "Kafka Producer", "Python (kafka-python)", "Publishes campus events to topic campus-events")
        Container(pulsar_prod, "Pulsar Producer", "Python (pulsar-client)", "Publishes campus events to topic campus-events")
        Container(kafka_cons, "Kafka Consumer", "Python (kafka-python)", "Validates, de-duplicates, writes latest status to Redis")
        Container(pulsar_cons, "Pulsar Consumer", "Python (pulsar-client)", "Validates, de-duplicates, writes latest status to Redis")
        Container(monitor, "Monitoring View", "Python", "Reads latest status from Redis only; shows it to the operator")
        ContainerDb(kafka, "Kafka Broker", "Apache Kafka 3.8.0, KRaft", "Durable event log, topic campus-events, 3 partitions")
        ContainerDb(pulsar, "Pulsar Broker", "Apache Pulsar 3.3.2 standalone", "Durable event log with per-subscription acks")
        ContainerDb(redis, "Redis", "Redis 7.4", "Latest status per source (hash campus:status), dedup set, TTLs")
        Container(prom, "Prometheus + Grafana", "Prometheus, Grafana", "Metrics and dashboards (Phase 6)")
        Container(falco, "Falco", "Falco", "Runtime detection on the greet service (Phase 6)")
    }

    Rel(student, monitor, "Views latest status")
    Rel(redteam, greet, "HTTP exploit input (port 5000, localhost-only)")
    Rel(kafka_prod, kafka, "Publishes events (SASL_SSL + ACL, Phase 3/5)")
    Rel(pulsar_prod, pulsar, "Publishes events (TLS + JWT, Phase 3/5)")
    Rel(kafka, kafka_cons, "Delivers events (consumer group)")
    Rel(pulsar, pulsar_cons, "Delivers events (subscription + ack)")
    Rel(kafka_cons, redis, "Writes latest status + dedup SETNX")
    Rel(pulsar_cons, redis, "Writes latest status + dedup SETNX")
    Rel(monitor, redis, "Reads latest status (HGETALL)")
    Rel(greet, redis, "No connection - isolated by design")
    Rel(prom, kafka, "Scrapes broker metrics")
    Rel(prom, redis, "Scrapes Redis metrics")
    Rel(falco, greet, "Watches syscalls of the helper binary")
```

### 2.2 ASCII — C4 Container

```
                        Minikube namespace: campus-events
  +------------------------------------------------------------------+
  |                                                                  |
  |  [Red Team] --HTTP 5000--> [Greet Service]                       |
  |    (exploit input)         Flask + C helper binary               |
  |                            (vuln build = target,                |
  |                             hardened build = fix)                |
  |                               |  NO connection to Redis/brokers |
  |                               |  (isolation by design)          |
  |                               v                                  |
  |                            [Falco] watches its syscalls          |
  |                                                                  |
  |  [Kafka Producer] --SASL_SSL--> [Kafka 3.8.0 KRaft]              |
  |  [Pulsar Producer] --TLS+JWT--> [Pulsar 3.3.2 standalone]       |
  |        |                                |        |               |
  |        |                          [Kafka Consumer]               |
  |        |                          [Pulsar Consumer]              |
  |        |                                |                       |
  |        +--------------------------------+                       |
  |                              | validate + dedup (SETNX)          |
  |                              v                                   |
  |                         [Redis 7.4]                              |
  |                    latest status (campus:status)                 |
  |                              ^                                   |
  |                              | HGETALL only                      |
  |                         [Monitoring View] <-- [Student]          |
  |                                                                  |
  |  [Prometheus + Grafana] scrapes Kafka / Pulsar / Redis metrics   |
  +------------------------------------------------------------------+
```

### 2.3 Container inventory

| Container | Image (planned) | Port | State |
| --- | --- | --- | --- |
| greet-service | `cyc386-greet-hardened` (local build, see §6) | 5000 | Designed (Dockerfile exists, never executed) |
| kafka | `apache/kafka:3.8.0` | 9092 (29093 controller, internal) | Compose design only; local-binary run verified |
| pulsar | `apachepulsar/pulsar:3.3.2` | 6650, 8080 | Compose design only; local-binary run verified |
| redis | `redis:7.4` | 6379 | Compose design only; local-binary run verified |
| kafka-producer / kafka-consumer | Python image, `src/event-streaming/` | — (client only) | Code run for real as local scripts |
| pulsar-producer / pulsar-consumer | Python image, `src/event-streaming/` | — (client only) | Code run for real as local scripts |
| monitor | Python image, `src/event-streaming/monitor.py` | — (client only) | Code run for real as a local script |
| prometheus / grafana / falco | Upstream images | — | Phase 6, not built yet |

---

## 3. Components (C4 level 3)

### 3.1 Greet service (the A3 component)

#### Mermaid — C4 Component (greet service)

```mermaid
C4Component
    title Component Diagram - Greet Service

    Container_Boundary(greet, "Greet Service (Flask + C helper)") {
        Component(web, "Flask App", "Python, app.py", "HTTP handler: reads 'name', applies web checks, calls the helper")
        Component(webcheck, "Web Input Checks", "Python, app.py", "Length limit 32 chars + character allow-list; HTTP 400 on violation")
        Component(helper, "C Helper Binary", "C, vuln.c / vuln_fixed.c", "greet() prints a greeting; vulnerable build has stack overflow + format string")
        Component(compiler, "Compiler Hardening", "gcc flags", "-fstack-protector-strong -D_FORTIFY_SOURCE=2 -fPIE -pie -Wl,-z,relro,-z,now (hardened build only)")
    }

    Rel(web, webcheck, "Validates input before calling helper")
    Rel(webcheck, helper, "Passes checked input via subprocess")
    Rel(helper, compiler, "Built with hardening flags (hardened build)")
```

#### ASCII — C4 Component (greet service)

```
  HTTP request (name=...)
        |
        v
  +------------------+     +---------------------+
  | Flask App        |---->| Web Input Checks    |
  | app.py           |     | 32-char limit +     |
  |                  |     | char allow-list     |
  +--------+---------+     +----------+----------+
           |                          | HTTP 400 on violation
           |                          v
           |               +---------------------+
           +-------------->| C Helper Binary     |
                           | vuln.c (target) /   |
                           | vuln_fixed.c (fix)  |
                           | built with gcc      |
                           | hardening flags     |
                           +---------------------+
```

The vulnerable build and the hardened build are **two separate images**
from the same Flask wrapper; only one runs at a time. The red team gets
the vulnerable image, the blue team swaps in the hardened image. The
swap is a deployment change, not a code change at demo time.

### 3.2 Event pipeline (the A4 components)

#### Mermaid — C4 Component (event pipeline)

```mermaid
C4Component
    title Component Diagram - Event Pipeline

    Container_Boundary(pipe, "Event Pipeline (Python, src/event-streaming)") {
        Component(events, "Event Schema", "Python, events.py", "Event fields, allow-lists for event_type and status, 4 KB size limit")
        Component(kprod, "Kafka Producer", "Python", "Builds events, publishes to topic campus-events")
        Component(pprod, "Pulsar Producer", "Python", "Builds events, publishes to topic campus-events")
        Component(kcons, "Kafka Consumer", "Python", "Reads group offsets, validates, dedups, writes Redis")
        Component(pcons, "Pulsar Consumer", "Python", "Acks per message, validates, dedups, writes Redis")
        Component(dedup, "Dedup Store", "Redis SETNX", "event_id recorded with 1 h expiry; duplicate delivery skipped")
        Component(status, "Latest Status Store", "Redis hash campus:status", "One entry per source, TTL on last-seen keys")
        Component(monitor, "Monitoring View", "Python, monitor.py", "Reads campus:status and prints it; read-only")
    }

    Rel(kprod, events, "Validates before publish")
    Rel(pprod, events, "Validates before publish")
    Rel(kcons, events, "Validates before store")
    Rel(pcons, events, "Validates before store")
    Rel(kcons, dedup, "SETNX event_id; skip if already seen")
    Rel(pcons, dedup, "SETNX event_id; skip if already seen")
    Rel(kcons, status, "HSET latest status per source")
    Rel(pcons, status, "HSET latest status per source")
    Rel(monitor, status, "HGETALL campus:status")
```

#### ASCII — C4 Component (event pipeline)

```
  [Kafka Producer] --publish--> [Kafka topic campus-events] --deliver--> [Kafka Consumer]
  [Pulsar Producer] --publish--> [Pulsar topic campus-events] --deliver--> [Pulsar Consumer]
                                        |                                  |
                                        |                                  v
                                        |                     +---------------------------+
                                        |                     | Event Schema (events.py)  |
                                        |                     | allow-list + 4 KB limit   |
                                        |                     +-------------+-------------+
                                        |                                   |
                                        |                          valid? ---+--- no: drop
                                        |                                   |
                                        |                          yes: SETNX dedup (1 h)
                                        |                                   |
                                        |                     already seen? -+-- yes: skip
                                        |                                   |
                                        |                          no: HSET campus:status
                                        |                                   |
                                        |                          [Redis 7.4] <--- [Monitoring View]
                                        |                                   (HGETALL only)
```

---

## 4. Zero Trust architecture (NIST SP 800-207)

### 4.1 The seven tenets, applied to this system

NIST SP 800-207 lists seven tenets of Zero Trust. Each one is applied
below to this platform, with what is already true, what is designed, and
what is still missing. Nothing here is claimed as implemented unless it
was verified in A3/A4.

| # | Tenet (NIST SP 800-207) | How it applies here | Status |
| --- | --- | --- | --- |
| 1 | All data sources and computing services are considered resources | Kafka topics, Pulsar topics, Redis keys, the greet service and every container are resources. There is no "trusted inside" — the laptop itself is not a trust zone. | Design |
| 2 | All communication is secured regardless of network location | Broker traffic moves from PLAINTEXT to SASL_SSL (Kafka) and TLS + JWT (Pulsar); Redis uses TLS + AUTH; the greet service is localhost-only and gets TLS in Phase 3. | **Not done** — PLAINTEXT in the lab; TLS is Phase 3/5 work (threats S-01, S-02, T-01, I-02) |
| 3 | Access to individual enterprise resources is granted on a per-session basis | Each producer/consumer gets its own SCRAM user or JWT, scoped to one topic; each Redis client authenticates; the monitoring view gets read-only access to one hash. | **Not done** — one shared Redis password in the lab; per-client credentials are Phase 5 (Vault) |
| 4 | Access is determined by dynamic policy, including observable state | The Policy Decision Point (see §4.2) decides from identity + device + behaviour: a producer that suddenly publishes 100× its normal rate, or a consumer connecting from an unexpected namespace, is denied. | Design only — no PDP exists yet |
| 5 | The enterprise monitors and measures the integrity and security posture of all owned and associated assets | Prometheus scrapes broker/Redis metrics; Falco watches the greet service syscalls; audit logs go to QRadar (design only). Posture = image scan results (Trivy), CIS benchmark checks, and Falco alerts. | Partially designed — Prometheus/Grafana/Falco are Phase 6; QRadar is design only |
| 6 | All resource authentication and authorisation are dynamic and strictly enforced before access is allowed | No broker or Redis access without authentication; no topic access without an ACL; no pod-to-pod traffic without a NetworkPolicy allow. Enforcement happens at the PEP before the resource is touched. | **Not done** — the lab relied on the localhost bind alone |
| 7 | The enterprise collects as much information as possible about the current state of assets, network infrastructure and communications and uses it to improve its security posture | Every decision is logged (broker audit log, Redis ACL log, K8s audit log, Falco alerts); logs feed the SIEM and the Phase 6 AI/ML anomaly detection, which feeds back into policy. | Design only |

### 4.2 Policy Decision Point / Policy Enforcement Point placement

In NIST SP 800-207 terms, the **Policy Decision Point (PDP)** is the
Policy Engine (decides) plus the Policy Administrator (enforces the
decision); the **Policy Enforcement Point (PEP)** is the component that
actually allows or blocks the request.

| Control point | Role in this system | Component that does it |
| --- | --- | --- |
| Kafka broker | PEP for topic access | Kafka ACL authoriser, fed by SCRAM identity; decisions from the ACL policy (PDP = ACL rules + Vault-issued credentials) |
| Pulsar broker | PEP for topic/admin access | Pulsar authorisation provider, fed by JWT claims; decisions from the JWT roles (PDP = JWT issuer + role policy) |
| Redis | PEP for key access | Redis ACL users (per-client users in Phase 5); decisions from the ACL file (PDP = Vault-issued ACL users) |
| Kubernetes API / admission | PEP for workload admission | OPA Gatekeeper / Kyverno (Phase 4): blocks pods that are root, have no resource limits, or use `:latest` |
| NetworkPolicy | PEP for pod-to-pod traffic | kube-network-policy / CNI: default-deny, explicit allows only (see §7.3) |
| Greet service | PEP for web input | Flask input checks (32-char limit + allow-list) in front of the C binary |
| Ingress / NodePort | PEP for external access | No public ingress exists; the only entry is a localhost-only NodePort (see §7.4) |
| Vault (Phase 5) | PDP for secrets | Vault policies decide which service identity may read which secret; short-lived dynamic credentials |

There is no single central PDP in this design. That is deliberate: the
platform is a student lab on one laptop, not an enterprise. Each resource
enforces its own policy at its own PEP, and the policies are written down
in one place (this blueprint + the Phase 4/5 manifests) so they can be
audited together. The trade-off is stated plainly: a central policy engine
would be cleaner, but it adds a component the team cannot operate in the
time available, and per-resource PEPs are the standard pattern for Kafka,
Pulsar and Redis anyway.

### 4.3 Trust algorithm inputs

The trust algorithm is the set of inputs the PDP uses to decide
allow/deny. For this system:

| Input | Source | Used by |
| --- | --- | --- |
| Client identity (SCRAM username / JWT subject / Redis ACL user) | Vault-issued credential (Phase 5) | Kafka ACL, Pulsar authz, Redis ACL |
| Requested resource (topic, key pattern, admin action) | The request itself | Kafka ACL, Pulsar authz, Redis ACL |
| Source workload identity (Kubernetes ServiceAccount, namespace) | K8s API / NetworkPolicy | NetworkPolicy, OPA/Gatekeeper |
| Image posture (Trivy scan result, signed or not) | CI (Phase 6) | Admission policy — a failed scan blocks the deploy |
| Behaviour (publish rate, failed-auth count, payload size) | Broker metrics, audit log | Falco rules + QRadar alerts (Phase 6); rate limits at the consumer |
| Time / session (credential age, token expiry) | Vault TTL, JWT expiry | Short-lived credentials; a token older than its TTL is rejected |

No behavioural scoring model exists yet — the Phase 6 AI/ML anomaly
detection is the part that would turn the behaviour input into a
score, and it is design only.

### 4.4 Assumed-breach rationale

Zero Trust starts from "assume breach". For this platform that means:

1. **The greet service is assumed compromised.** It is deliberately
   vulnerable in the red-team build (E-01 was demonstrated: HTTP 200,
   `flag{stack_overflow_via_http}`). The design therefore isolates it:
   it has no network path to Kafka, Pulsar or Redis (no ServiceAccount
   that can reach them, no NetworkPolicy allow, no credentials). A
   successful exploit gets the flag file and the container — nothing
   else. That is the whole point of the red-team exercise.
2. **A broker credential is assumed leaked.** That is why each
   producer/consumer gets its own SCRAM user or JWT, scoped to one
   topic, instead of one shared credential. A leaked producer
   credential can publish fake events to one topic (threat S-04, partly
   mitigated by consumer-side validation) but cannot read other topics,
   cannot create or delete topics, and cannot touch Redis.
3. **The laptop network is assumed hostile.** The lab machine may be on
   a shared campus network. That is why every service binds 127.0.0.1,
   why TLS is required even for loopback-adjacent traffic in the
   hardened design, and why no public ingress exists.
4. **The CI pipeline is assumed attackable.** That is why images are
   scanned (Trivy) and admission policies block unsigned or unscanned
   images — a compromised pipeline step cannot silently deploy a
   backdoored image (threat T-05).

### 4.5 Mermaid — Zero Trust data flow

```mermaid
flowchart TD
    subgraph Subject["Subject (requesting access)"]
        P["Producer / Consumer / Operator"]
    end
    subgraph PEP["Policy Enforcement Point"]
        B["Broker / Redis / K8s API / NetworkPolicy"]
    end
    subgraph PDP["Policy Decision Point"]
        PE["Policy Engine\n(ACL rules, JWT roles,\nVault policy, admission policy)"]
        PA["Policy Administrator\n(Vault: issues short-lived credentials)"]
    end
    subgraph Resource["Resource"]
        T["Kafka topic / Pulsar topic / Redis key / Pod"]
    end
    subgraph Telemetry["Telemetry (feeds the decision)"]
        M["Prometheus metrics"]
        F["Falco alerts"]
        L["Audit logs -> QRadar (design only)"]
    end

    P -->|"1. Request + credential"| B
    B -->|"2. Ask: may this identity do this?"| PE
    PE -->|"3. Policy + trust-algorithm inputs"| PA
    PA -->|"4. Decision: allow / deny"| B
    B -->|"5a. Allow: forward to resource"| T
    B -->|"5b. Deny: reject + log"| L
    T -->|"6. Access logged"| L
    M -->|"Behaviour input"| PE
    F -->|"Behaviour input"| PE
    L -->|"Behaviour input"| PE
```

### 4.6 ASCII — Zero Trust data flow

```
  Subject                     PEP                         PDP
  (producer /                 (broker / Redis /           (Policy Engine +
   consumer /                  K8s API /                   Policy Administrator /
   operator)                   NetworkPolicy)              Vault)
     |                              |                              |
     | 1. Request + credential      |                              |
     +----------------------------->|                              |
     |                              | 2. Ask: may this identity    |
     |                              |    do this?                  |
     |                              +----------------------------->|
     |                              |                              |
     |                              | 3. Policy + trust inputs     |
     |                              |    (identity, resource,      |
     |                              |     posture, behaviour)      |
     |                              |                              |
     |                              | 4. Decision: allow / deny    |
     |                              |<-----------------------------+
     |                              |                              |
     |                              | 5a. Allow -> forward to      |
     |                              |     resource (topic / key)   |
     |                              |                              |
     |                              | 5b. Deny -> reject + log     |
     |                              |                              |
  Telemetry feeds the decision: Prometheus metrics, Falco alerts,
  audit logs (-> QRadar, design only). A denied request is logged
  and counts toward the behaviour input for the next decision.
```

---

## 5. SABSA layered model

SABSA (Sherwood Applied Business Security Architecture) is used here as
the brief requires (§3 item 2, §4). Each layer answers one question, from
business intent down to components. One table per layer.

### 5.1 Layer 1 — Business (contextual): why does this system exist?

| SABSA element | This system |
| --- | --- |
| Business drivers | A campus needs to know the latest status of its rooms, labs and equipment; a university course needs a realistic platform on which students can attack and defend a real system |
| Business processes | Campus event reporting (sensors/equipment report status); security demonstration (red team attacks, blue team defends) |
| Business risk | Wrong or missing status leads to unnoticed equipment failure; a compromised monitoring system hides real incidents; a student demo that leaks real data harms real people |
| Business assets | The event history (Kafka/Pulsar log), the latest status (Redis), the demo flag (A3), the team's reputation with the instructor |
| Business security goal | Events are trustworthy (authentic, unaltered, attributable); the vulnerable component cannot compromise the rest of the platform |

### 5.2 Layer 2 — Information (conceptual): what information matters?

| SABSA element | This system |
| --- | --- |
| Information assets | Campus events (event_id, source, event_type, status, timestamp); latest status per source; dedup records; audit logs; broker ACLs; credentials |
| Information classification | Events: internal, dummy data only — no personal data. Credentials and JWT signing keys: confidential. Audit logs: internal. The flag: restricted to the demo. |
| Information lifecycle | Event published → validated → stored in the log (retention: lab run only) → latest status written to Redis (TTL 1 h for dedup, last-seen TTLs) → read by the monitoring view → deleted when the demo ends (`docker compose down -v` / namespace delete) |
| Information security attributes | Authenticity (who published it), integrity (unaltered in transit), availability (brokers up for the demo), accountability (who did what, in the audit log) |

### 5.3 Layer 3 — Security Services (logical): what security services are needed?

| SABSA element | This system |
| --- | --- |
| Identification & authentication | SCRAM (Kafka), JWT (Pulsar), Redis AUTH/ACL, Kubernetes ServiceAccounts, Flask input checks as a weak authenticator of last resort for the greet service |
| Access control | Kafka ACLs, Pulsar authorisation, Redis ACLs, Kubernetes RBAC + NetworkPolicies, OPA/Gatekeeper admission |
| Confidentiality | TLS 1.3 in transit (Kafka SASL_SSL, Pulsar TLS, Redis TLS); AES-256 at rest for volumes (Phase 5); no secrets in submitted files |
| Integrity | Schema validation (allow-list + 4 KB limit), dedup (SETNX), image signing + Trivy scans, compiler hardening for the C binary |
| Non-repudiation / accountability | Broker audit logs, Redis ACL log, K8s audit log, Falco alerts → QRadar (design only) |
| Availability | Consumer restart/resume from committed offsets (verified in A4), Pulsar redelivery on unacknowledged messages (verified in A4), single-node lab accepted as a limitation — no HA in the demo |
| Monitoring & response | Prometheus + Grafana (Phase 6), Falco runtime rules (Phase 6), QRadar correlation (design only) |

### 5.4 Layer 4 — Technology (physical): what technology implements it?

| SABSA element | This system |
| --- | --- |
| Platforms | WSL Ubuntu on the student's laptop; Minikube (Kubernetes); Docker; GitHub Actions |
| Security products | Apache Kafka 3.8.0 (KRaft), Apache Pulsar 3.3.2, Redis 7.4, HashiCorp Vault (Phase 5), OPA Gatekeeper / Kyverno (Phase 4), Trivy, SonarQube + CodeQL (Phase 6), Falco, Prometheus/Grafana (Phase 6), QRadar (design only) |
| Network | Docker internal network `campus-net` (`internal: true`); Kubernetes namespaces + NetworkPolicies; all external binds 127.0.0.1 only |
| Cryptography | TLS 1.3, SCRAM-SHA-512, JWT (RS256), AES-256, bcrypt/argon2 for any stored password (Vault handles this in Phase 5) |
| Identity store | Vault (Phase 5) for service credentials; Kubernetes ServiceAccounts for workload identity; no human user store — the demo has one operator |

### 5.5 Layer 5 — Component (detailed): the actual components

| SABSA element | This system |
| --- | --- |
| Components | See §2.3 (container inventory) and §3 (component diagrams): greet service, Kafka/Pulsar producers and consumers, monitoring view, Kafka, Pulsar, Redis, Prometheus/Grafana, Falco |
| Component security properties | Greet service: non-root (uid 10001), read-only root FS, `--cap-drop=ALL`, `/tmp` tmpfs only; brokers: auth + ACLs + TLS; Redis: AUTH + TLS + ACL; all pods: Pod Security Standards `restricted`, resource limits, no `:latest` |
| Configuration artefacts | `docker/docker-compose.yml`, `docker/configs/server.properties`, `docker/configs/redis.conf`, `docker/greet-service/Dockerfile`, K8s manifests (Phase 4), Terraform + Vault config (Phase 5) |
| Verification | A3 evidence (exploit HTTP 200, hardened HTTP 400, checksec), A4 evidence (12 Kafka + 10 Pulsar events, restart/dedup/redelivery tests, NOAUTH/WRONGPASS/PONG), Trivy + SAST in CI (Phase 6) |

---

## 6. Docker design

### 6.1 Multi-stage image strategy

Every custom image follows the same two-stage pattern, taken from the
A3 hardened Dockerfile (`docker/greet-service/Dockerfile`) and applied
to the Python services:

- **Stage 1 — build.** A full image with compilers and build tools.
  It compiles the C binary (with the hardening flags in §3.1) and
  installs Python dependencies. Nothing from this stage reaches the
  runtime except the compiled artefacts.
- **Stage 2 — runtime.** A slim image with only the runtime, the
  application code and the compiled binary. No compiler, no package
  manager cache, no build tools — so a compromised container has
  nothing to build with.

Runtime hardening, applied to every custom image:

| Control | How | Source |
| --- | --- | --- |
| Non-root user | `USER appuser` (uid 10001); no process runs as root | A3 Dockerfile |
| Read-only root filesystem | `--read-only` at run time; only `/tmp` is a tmpfs | A3 Dockerfile |
| No capabilities | `--cap-drop=ALL` | A3 Dockerfile |
| No `:latest` tags | Every image pinned by version (see §6.2) | Brief §5 item 5 |
| Minimal base | Slim runtime image; `apt` lists removed after install | A3 Dockerfile |
| Scan before deploy | Trivy scan in CI, failing the build on HIGH/CRITICAL (Phase 6) | Brief §5 items 5, 10 |

**Status:** the greet-service Dockerfile exists and is written this way,
but it was never executed (Docker was unavailable on the lab machine).
The Python service Dockerfiles do not exist yet — they are Phase 4 work.
This section is therefore design, not a record of a build.

### 6.2 Image inventory

| Image | Base / source | Purpose | Tag rule |
| --- | --- | --- | --- |
| `cyc386-greet-hardened` | `ubuntu:24.04`, multi-stage, `vuln_fixed.c` | Hardened greet service (blue team) | Pinned, built locally |
| `cyc386-greet-vuln` | `ubuntu:24.04`, multi-stage, `vuln.c` | Vulnerable greet service (red team) — same wrapper, vulnerable binary | Pinned, built locally; never deployed outside the demo |
| `apache/kafka:3.8.0` | Upstream | Kafka broker, KRaft mode | Pinned `3.8.0` |
| `apachepulsar/pulsar:3.3.2` | Upstream | Pulsar standalone broker | Pinned `3.3.2` |
| `redis:7.4` | Upstream | Redis, `--requirepass`, AOF on | Pinned `7.4` |
| `cyc386-event-python` | `python:3.12-slim`, multi-stage | Kafka/Pulsar producers, consumers, monitoring view (one image, different entry points) | Pinned, built locally |
| `prom/prometheus`, `grafana/grafana`, `falcosecurity/falco` | Upstream | Phase 6 monitoring and runtime detection | Pinned at Phase 6 build time |

### 6.3 Network segmentation

Docker Compose (`docker/docker-compose.yml`) already defines the
segmentation that the Kubernetes design mirrors:

- **One internal network, `campus-net`, with `internal: true`.**
  Containers on it can talk to each other and to nothing outside the
  host. There is no route from `campus-net` to the internet or to the
  campus LAN.
- **Localhost-only port publishing.** The only ports visible on the
  host are published on `127.0.0.1`: Kafka 9092, Pulsar 6650 and 8080,
  Redis 6379, greet service 5000. Nothing is published on `0.0.0.0`.
  Verified for the local-binary run with `ss -tlnp` (A4 evidence 11);
  the same binds are written in the Compose file.
- **No published controller port.** Kafka's controller listener (29093)
  is internal to the network only; it is never published to the host.
- **Greet service isolation.** The greet service is on the same
  Compose network in the A4 file only because the A4 file does not
  contain it — in the Final Lab Compose file (Phase 4) the greet
  service gets its **own network** with no route to `campus-net`.
  It must not be able to reach Kafka, Pulsar or Redis even if it is
  compromised. This is the network-level enforcement of the
  assumed-breach rationale in §4.4.

### 6.4 Volumes and data

| Volume | Content | Persistence |
| --- | --- | --- |
| `kafka-data` | Kafka log (`/var/lib/kafka/data`) | Named volume; deleted with `docker compose down -v` after the demo |
| `pulsar-data` | Pulsar data (`/pulsar/data`) | Named volume; deleted after the demo |
| `redis-data` | Redis AOF (`/data`) | Named volume; deleted after the demo |

All data is dummy data. Nothing persists after the demo, and no volume
is ever backed up or copied off the laptop.

---

## 7. Kubernetes design

Target: Minikube on the student's laptop in WSL Ubuntu — the same route
already proven for CSC418 (Minikube v1.39.0, Kubernetes v1.37.0). The
manifests themselves do not exist yet; `k8s/` is empty and Phase 4
(25 December) builds them. This section is the design those manifests
must follow.

### 7.1 Namespace layout

| Namespace | Contents | Why separate |
| --- | --- | --- |
| `campus-events` | Kafka, Pulsar, Redis, producers, consumers, monitoring view | The event pipeline — the system under test |
| `campus-events` (same namespace, separate NetworkPolicy) | Greet service (vulnerable and hardened, one at a time) | Same namespace keeps the demo simple; isolation is by NetworkPolicy, not by namespace (see §7.3) |
| `monitoring` | Prometheus, Grafana, Falco | Observability must keep running even if the application namespace is torn down |
| `kube-system` | Minikube internals | Untouched |
| `vault` (Phase 5) | Vault | Secrets must not live in the application namespace |

A single application namespace is a deliberate simplification for a
laptop demo. In a real deployment the greet service would get its own
namespace; here the NetworkPolicy in §7.3 provides the isolation, and
the trade-off is written down rather than hidden.

### 7.2 Workload placement

| Workload | Kind | Replicas (demo) | Notes |
| --- | --- | --- | --- |
| Kafka broker | StatefulSet, 1 replica | 1 | KRaft single node; replication factor 1 — accepted limitation, stated in A4 security-notes §3 |
| Pulsar standalone | StatefulSet, 1 replica | 1 | Standalone, not clustered — see §9 |
| Redis | StatefulSet, 1 replica | 1 | AOF persistence via PVC |
| Greet service | Deployment, 1 replica | 1 | Vulnerable or hardened image, swapped at demo time |
| Kafka/Pulsar producers | Jobs (run once, exit) | — | Producers publish a fixed set of demo events and exit; they are not long-running |
| Kafka/Pulsar consumers | Deployments, 1 replica each | 1 each | Long-running; resume from committed offsets on restart (verified behaviour in A4) |
| Monitoring view | Job or short-lived Pod | — | Reads Redis and prints; run on demand |
| Prometheus / Grafana / Falco | Deployments / DaemonSet (Falco) | 1 each | Phase 6; Falco as a DaemonSet so it sees every node |

Resource limits are mandatory on every pod (admission policy enforces
it, §7.3). The laptop is small; Kafka gets 1 Gi memory / 1 CPU, Pulsar
512 Mi / 0.5 CPU, Redis 256 Mi / 0.5 CPU, greet service 256 Mi / 0.5 CPU.

### 7.3 NetworkPolicies and Pod Security

**Default deny.** Every namespace in this design gets a default-deny
NetworkPolicy: no ingress, no egress, unless an explicit policy allows
it. The explicit allows are:

| From | To | Port | Purpose |
| --- | --- | --- | --- |
| kafka-producer Pod | kafka Service | 9092 | Publish events |
| kafka-consumer Pod | kafka Service | 9092 | Consume events |
| pulsar-producer Pod | pulsar Service | 6650 | Publish events |
| pulsar-consumer Pod | pulsar Service | 6650 | Consume events |
| kafka-consumer / pulsar-consumer Pods | redis Service | 6379 | Write status + dedup |
| monitor Pod | redis Service | 6379 | Read status (HGETALL) |
| prometheus Pod | kafka / pulsar / redis Services | 9092 / 8080 / 6379 | Scrape metrics |
| (laptop host, via NodePort) | greet Service | 5000 | Demo access, localhost-only (see §7.4) |
| greet Service | — (no egress) | — | **No egress at all.** The greet service cannot reach Kafka, Pulsar, Redis, or the internet. This is the network enforcement of §4.4. |

**Pod Security Standards — `restricted` profile** on every namespace:
run as non-root (uid 10001), `allowPrivilegeEscalation: false`,
`readOnlyRootFilesystem: true`, drop ALL capabilities, no host network /
host PID / host IPC, seccomp profile `RuntimeDefault`.

**Admission policy (OPA Gatekeeper / Kyverno, Phase 4):** deny any pod
that runs as root, has no resource limits, uses an `:latest` image, or
mounts a host path. The brief requires both Kyverno and OPA Gatekeeper
(§5 item 3); the Phase 4 decision is to deploy one of them (Gatekeeper)
and document the other as evaluated-but-not-deployed, rather than run
both on a laptop that cannot afford the overhead. That decision is
recorded here so Phase 4 does not have to re-argue it.

**RBAC:** one ServiceAccount per workload, least privilege. Producers
and consumers get no API access at all. Only the CI ServiceAccount
(Phase 6) may create/update Deployments, and only in `campus-events`.
No ServiceAccount gets cluster-admin.

### 7.4 Ingress approach

**No public ingress.** There is no Ingress controller, no LoadBalancer
and no public hostname in this design.

- The greet service is exposed as a **NodePort service bound to
  localhost only** (Minikube `minikube service` / `kubectl port-forward
  127.0.0.1:5000:5000`). The red team reaches it from the same laptop
  only.
- Kafka, Pulsar and Redis are **ClusterIP services only** — reachable
  from inside the cluster and from nothing else.
- Prometheus/Grafana are reached by `kubectl port-forward` on
  127.0.0.1 for the demo.

Reason: the demo is on one laptop in a room. Any public exposure would
add attack surface with zero benefit, and would break the localhost-only
guarantee the whole threat model rests on (threats S-01, S-02, E-03 are
contained in the lab only by that bind).

### 7.5 Service mesh decision

**Decision: no service mesh.**

A service mesh (Istio, Linkerd) would give mutual TLS between every pod
and fine-grained traffic policy, but it is not used here, for three
reasons:

1. **The brokers already do their own mTLS/auth.** Kafka SASL_SSL and
   Pulsar TLS + JWT authenticate the actual application traffic. A mesh
   would add a second TLS layer on top of traffic that is already
   authenticated at the application layer.
2. **The laptop cannot afford it.** A mesh sidecar per pod roughly
   doubles the memory footprint of the small Python services, and
   Minikube on WSL is already tight with Kafka + Pulsar + Redis.
3. **NetworkPolicies cover the isolation requirement.** The isolation
   that matters here — the greet service cannot reach the brokers, and
   only named workloads can reach named services — is exactly what
   NetworkPolicies do, with no sidecars.

What replaces the mesh: Kubernetes NetworkPolicies (default-deny +
explicit allows, §7.3) for isolation, and broker-level mTLS/auth
(Kafka SASL_SSL, Pulsar TLS + JWT, Redis TLS + AUTH) for
authentication and encryption. This is documented as a deliberate
trade-off, not an omission: if the platform ever grew beyond one laptop,
a mesh would be the first thing to revisit.

---

## 8. Event-driven security design

This section turns the gaps named in the threat model (S-01, S-02, T-01,
I-02, E-03) and in A4 security-notes §3 into a concrete design. The lab
ran PLAINTEXT with no auth; the design below is what Phase 3/5 must
build. **None of it is implemented yet.**

### 8.1 Kafka — SCRAM + ACLs

| Control | Design |
| --- | --- |
| Transport | `SASL_SSL` listener on 9092; TLS 1.3; the old PLAINTEXT listener is removed, not left alongside |
| Authentication | SCRAM-SHA-512; one SCRAM user per client (e.g. `producer-campus`, `consumer-campus-kafka`); credentials issued by Vault (Phase 5), never in `.env` |
| Authorisation | ACLs: each producer may `WRITE` only topic `campus-events`; each consumer may `READ` only topic `campus-events` and its own consumer group; nobody except the operator may `CREATE`/`DELETE` topics or `ALTER` configs (threats S-01, E-03) |
| Controller | Controller listener (29093) stays internal and uses mTLS between broker and controller |
| Audit | Broker authorisation failures and topic create/delete logged; forwarded to QRadar (design only) — threat R-01 |

### 8.2 Pulsar — JWT + TLS

| Control | Design |
| --- | --- |
| Transport | TLS on 6650 (broker) and 8080 (admin REST); TLS 1.3; plain ports closed |
| Authentication | JWT, RS256; tokens issued by Vault (Phase 5) with short expiry; one role per client (`producer`, `consumer`) |
| Authorisation | Pulsar authorisation provider: producers may publish to `campus-events` only; consumers may subscribe only; admin REST requires the operator role (threats S-02, E-03) |
| Audit | Authentication failures and admin actions logged; forwarded to QRadar (design only) — threat R-01 |

### 8.3 Redis — TLS + AUTH

| Control | Design |
| --- | --- |
| Transport | TLS on 6379; `protected-mode yes`; bind to the pod IP only (ClusterIP service, no NodePort) |
| Authentication | `AUTH` with a Vault-issued password (Phase 5); the lab's single shared password is replaced by per-client ACL users: producers/consumers get write access to `campus:*` keys only, the monitoring view gets read-only access to `campus:status` |
| Authorisation | Redis ACLs: `+HSET +SETNX +HGETALL +GET` scoped to key patterns; no `FLUSHALL`, no `CONFIG`, no `DEBUG` for any application client (threats S-03, T-02) |
| Audit | ACL failures logged; forwarded to QRadar (design only) |

### 8.4 Schema validation

Validation happens **twice**: once at the producer (before publish) and
once at the consumer (before store). The consumer-side check is the one
that matters, because a producer can be bypassed (threat S-04). The
rules, from `src/event-streaming/events.py` and verified in A4 evidence
11:

- `event_type` and `status` must be on the allow-list.
- Every field present and non-empty; `timestamp` present and parseable.
- Payload at most 4 KB; anything larger is dropped, never stored.
- Unknown fields are rejected, not ignored.

Schema evolution rule for Phase 3: new fields are added as optional
only; removing or renaming a field is a breaking change and needs a new
topic version. There is no Schema Registry in this design — the A4
producers and consumers share one `events.py`, and that file is the
schema. A registry would be the right answer at scale; for two Python
scripts it is unnecessary weight, and the trade-off is recorded here.

### 8.5 Exactly-once / dedup semantics

Kafka and Pulsar both deliver **at-least-once**: a consumer can see the
same event twice (after a restart, or after an unacknowledged
redelivery). True exactly-once would need Kafka transactions or Pulsar
transactions, which are not used here. Instead the design uses
**effectively-once processing**:

1. Every event carries a unique `event_id` (e.g. `EVT-001`).
2. Before storing, the consumer runs `SETNX dedup:<event_id> 1` with a
   1-hour expiry in Redis.
3. If SETNX returns 0, the event was already processed — skip it.
4. If SETNX returns 1, store the event (HSET `campus:status`) and then
   commit the offset / acknowledge the message.

Verified in A4: re-publishing EVT-001 was skipped, Redis stayed at 12
distinct Kafka events (evidence 05); Pulsar redelivery delivered the
same message again and it was handled the same way (evidence 09).
Ordering is not guaranteed across partitions — the monitoring view shows
the latest status per source, which is order-independent by design.

---

## 9. Data-flow + trust-boundary diagram

This diagram ties the architecture back to the STRIDE threat model
(`02-threat-model-STRIDE-DRAFT.md`). Threat IDs are marked on the flows
they apply to.

### 9.1 Mermaid — data flow with trust boundaries

```mermaid
flowchart LR
    subgraph TB1["Trust boundary 1: the laptop (everything inside is localhost-only)"]
        subgraph TB2["Trust boundary 2: the event pipeline (authenticated brokers)"]
            P1["Campus service\n(simulated producer)"]
            K["Kafka 3.8.0\nSASL_SSL + ACL"]
            PU["Pulsar 3.3.2\nTLS + JWT"]
            KC["Kafka consumer"]
            PC["Pulsar consumer"]
            R["Redis 7.4\nTLS + AUTH + ACL"]
            M["Monitoring view"]
        end
        subgraph TB3["Trust boundary 3: the greet service (assumed compromised)"]
            G["Greet service\nFlask + C binary"]
            RT["Red team"]
        end
    end
    OP["Operator / student"]
    CI["GitHub Actions CI"]
    V["Vault (Phase 5)"]

    P1 -->|"publish (S-01, S-02, S-04, T-01)"| K
    P1 -->|"publish (S-01, S-02, S-04, T-01)"| PU
    K -->|"deliver (I-02)"| KC
    PU -->|"deliver (I-02)"| PC
    KC -->|"validate + dedup + HSET (T-02, D-01)"| R
    PC -->|"validate + dedup + HSET (T-02, D-01)"| R
    M -->|"HGETALL read-only"| R
    OP -->|"view"| M
    RT -->|"HTTP exploit input (E-01, I-01, D-02)"| G
    G -.->|"NO PATH - blocked by NetworkPolicy (E-02)"| K
    G -.->|"NO PATH - blocked by NetworkPolicy (E-02)"| R
    CI -->|"build + scan + deploy (T-04, T-05)"| TB1
    V -->|"issue credentials"| K
    V -->|"issue credentials"| PU
    V -->|"issue credentials"| R
```

### 9.2 ASCII — data flow with trust boundaries

```
  TRUST BOUNDARY 1: the laptop (all binds 127.0.0.1 / ClusterIP)
  +================================================================+
  |                                                                |
  |  TRUST BOUNDARY 2: event pipeline (authenticated brokers)      |
  |  +----------------------------------------------------------+  |
  |  |                                                          |  |
  |  |  [Campus service] --publish--> [Kafka 3.8.0]            |  |
  |  |   (simulated)      S-01,S-02,  SASL_SSL + ACL           |  |
  |  |                    S-04,T-01      | deliver (I-02)     |  |
  |  |                                   v                    |  |
  |  |  [Campus service] --publish--> [Pulsar 3.3.2]           |  |
  |  |                    S-01,S-02,  TLS + JWT               |  |
  |  |                    S-04,T-01      | deliver (I-02)     |  |
  |  |                                   v                    |  |
  |  |                       [Kafka consumer]                   |  |
  |  |                       [Pulsar consumer]                  |  |
  |  |                              | validate + dedup + HSET  |  |
  |  |                              | (T-02, D-01)             |  |
  |  |                              v                          |  |
  |  |                       [Redis 7.4]  TLS + AUTH + ACL     |  |
  |  |                              ^                          |  |
  |  |                              | HGETALL read-only        |  |
  |  |                       [Monitoring view] <--- [Operator] |  |
  |  +----------------------------------------------------------+  |
  |                                                                |
  |  TRUST BOUNDARY 3: greet service (ASSUMED COMPROMISED)        |
  |  +----------------------------------------------------------+  |
  |  |  [Red team] --HTTP exploit input--> [Greet service]      |  |
  |  |                  (E-01, I-01, D-02)  Flask + C binary   |  |
  |  |                                                          |  |
  |  |  Greet service - - X - -> Kafka   (NO PATH: NetworkPolicy)|
  |  |  Greet service - - X - -> Redis   (NO PATH: NetworkPolicy)|
  |  +----------------------------------------------------------+  |
  |                                                                |
  |  [GitHub Actions CI] --build/scan/deploy--> platform (T-04,T-05)|
  |  [Vault, Phase 5] --issues credentials--> Kafka, Pulsar, Redis |
  +================================================================+
```

### 9.3 How each trust boundary maps to the STRIDE model

| Flow / boundary | Threats | Control in this blueprint |
| --- | --- | --- |
| Producer → broker | S-01, S-02 (unauthenticated publish), S-04 (fake events), T-01 (tampering in transit), I-02 (plaintext readable) | SASL_SSL / TLS + JWT, per-client credentials, consumer-side validation (§8) |
| Broker → consumer | I-02, S-01, S-02 | Same as above; consumers authenticate with their own credentials |
| Consumer → Redis | S-03, T-02 | Redis AUTH + per-client ACLs, key-pattern scoping (§8.3) |
| Producer/consumer → Redis (oversized payload) | D-01 | 4 KB limit, SETNX dedup (§8.4, §8.5) |
| Red team → greet service | E-01 (overflow → code execution), I-01 (format string leak), D-02 (oversized input) | Web input checks + hardened binary; the vulnerable build is the intentional target (§3.1) |
| Greet service → rest of platform | E-02 (container escape / lateral movement) | No egress NetworkPolicy, no credentials, no shared network (§6.3, §7.3) |
| Broker admin (topic create/delete, ACL change) | E-03, R-01 | Operator-only ACLs, audit logging to QRadar (design only) (§8.1, §8.2) |
| CI → platform | T-04 (image tampering), T-05 (pipeline tampering) | Trivy scans, admission policy, pinned tags (§6, §7.3) |
| No audit trail | R-01, R-02 | Broker/Redis/K8s audit logs + Falco → QRadar (design only) (§5.3) |

---

## 10. Design decisions

Alternatives considered, and why each choice was made. Every decision
here is the team's, recorded so the final report and the viva defence
can show the reasoning rather than only the outcome.

| # | Decision | Chosen | Alternative considered | Why |
| --- | --- | --- | --- | --- |
| D-01 | Kafka consensus | KRaft (no ZooKeeper) | ZooKeeper ensemble | KRaft is the supported mode in Kafka 3.8.0; one fewer service to run and secure on a laptop. Already used in the A4 lab. |
| D-02 | Pulsar deployment | Standalone (single node) | Clustered (BookKeeper + broker + ZooKeeper) | A cluster needs 3+ bookies and ZooKeeper; the laptop cannot run it alongside Kafka. Standalone gives the same pub/sub and ack semantics for the demo. Replication is the accepted limitation. |
| D-03 | Redis deployment | Single node, AOF persistence | Redis Cluster / Sentinel | One node is enough for latest-status storage; clustering adds failure modes the demo does not need. AOF gives crash recovery. |
| D-04 | Brokers: one or two? | Both Kafka and Pulsar | Kafka only | The brief allows "Kafka and/or Pulsar"; running both shows the comparison from A4 Task 1 in a real system and gives the consumers two independent paths. Cost: more memory, accepted. |
| D-05 | Service mesh | None — NetworkPolicies + broker-level mTLS/auth | Istio / Linkerd | See §7.5: brokers already authenticate; sidecars double memory; NetworkPolicies cover the isolation need. |
| D-06 | Ingress | None — localhost-only NodePort / port-forward | NGINX Ingress + hostname | No public exposure is needed for a laptop demo; any ingress adds attack surface and breaks the localhost-only guarantee. |
| D-07 | Secrets | Vault (Phase 5) | `.env` files | `.env` was the A4 lab method (mode 600, never submitted) and is acceptable for a lab, but the brief requires Vault and the plaintext-password mistake from an earlier project must not repeat. |
| D-08 | Policy engine | OPA Gatekeeper (one engine) | Kyverno + Gatekeeper both | Brief §5 item 3 names both; running both on Minikube is heavy. Gatekeeper is chosen; Kyverno is recorded as evaluated-but-not-deployed. |
| D-09 | Schema Registry | None — shared `events.py` is the schema | Confluent Schema Registry / Pulsar Schema | Two Python scripts share one file; a registry is the right answer at scale but unnecessary weight here. |
| D-10 | Exactly-once | Effectively-once via SETNX dedup | Kafka transactions / Pulsar transactions | Transactions add complexity and need idempotent producers configured end-to-end; SETNX dedup was verified in A4 and is sufficient for latest-status storage. |
| D-11 | SIEM | QRadar, documented-as-design only | Real QRadar deployment | No access exists. Claiming a deployment would be false; the design documents the log flow, the rules and the handover point instead. |
| D-12 | AI/ML anomaly detection | Small evaluated prototype (Phase 6) | Full model on live traffic | No dataset exists yet; the honest scope is a small prototype evaluated on demo metrics/logs, not a production detector. |
| D-13 | Greet service isolation | Separate network (Docker) / no-egress NetworkPolicy (K8s) | Same network, rely on the hardened binary | The vulnerable build is intentionally exploitable; relying on the binary to contain the attacker contradicts the assumed-breach tenet (§4.4). |
| D-14 | Namespace layout | One application namespace + separate `monitoring` | One namespace per service | Simpler to operate and demo on a laptop; isolation is by NetworkPolicy, and the trade-off is stated in §7.1. |

---

## 11. What is still open (carried to Phase 3/4)

1. **No Kubernetes manifests exist yet.** `k8s/` is empty. Phase 4
   (25 December) builds them from this blueprint.
2. **No broker authentication exists yet.** Kafka SCRAM + ACLs, Pulsar
   JWT + TLS, Redis TLS + per-client ACLs are design only (§8). Phase 3
   (code) and Phase 5 (Vault) implement them.
3. **No TLS anywhere yet.** The lab ran PLAINTEXT. Certificates (even
   self-signed, for the lab) are a Phase 3/5 task.
4. **No CI pipeline exists yet.** GitHub Actions + Trivy + SonarQube +
   CodeQL are Phase 6.
5. **No monitoring exists yet.** Prometheus/Grafana/Falco are Phase 6;
   QRadar is design only and stays that way.
6. **Diagram rendering.** The Mermaid blocks in this document were not
   rendered to PNG on this machine (`mmdc` and `dot` are not
   installed). Rendering is a laptop step: install the Mermaid CLI
   (`npm install -g @mermaid-js/mermaid-cli`) and run it against the
   code blocks in §1–§4 and §9, or paste them into the Mermaid live
   editor. Until then the ASCII versions are the readable diagrams.
7. **The A4 architecture PNG** (`docs/A4-architecture-diagram.png`)
   was not viewable from this machine and is not described here. If the
   team wants it referenced, it should be checked against §2 and any
   difference noted in the final report.

## 12. Sources

- Brief: `~/workspace/user/files/SSD_Lab_Final_Project_Fall_2026.doc`
  (§4 domains, §5 requirements, §6 Phase 2, §7 rubric).
- `01-SRD-DRAFT.md` — system scope, requirements SR-01…SR-16.
- `02-threat-model-STRIDE-DRAFT.md` — threat IDs referenced in §9.
- `A4-README.md`, `A4-kafka-pulsar-redis-comparison.md`,
  `A4-security-notes.md` — verified A4 behaviour and stated gaps.
- `docker/docker-compose.yml`, `docker/configs/server.properties`,
  `docker/configs/redis.conf`, `docker/greet-service/Dockerfile` —
  the topology and image design this blueprint extends.
- NIST SP 800-207, *Zero Trust Architecture* (7 tenets, PDP/PEP, trust
  algorithm) — §4.
- SABSA (Sherwood Applied Business Security Architecture) layered
  model — §5.
- C4 model (Simon Brown) — context, container, component — §1–§3.
