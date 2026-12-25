# Threat Model — STRIDE

**Project:** End-to-End Secure Cloud-Native DevSecOps Platform — Campus Event Monitoring System (CYC386 Lab Final)
**Course:** CYC386 Secure Software Design & Development, Fall 2026
**Instructor:** Engr. Muhammad Ahmad Nawaz
**Team:** Zohaib Ahmad Tariq (FA23-BCT-054) — Lead Developer; Muhammad Naeem (FA23-BCT-027) — Security Analyst
**Version:** 1.0 — 23 December 2026
**Status:** FINAL for Phase 1 (brief §6). Replaces `02-threat-model-STRIDE-DRAFT.md`, which is kept untouched as the working draft.
**Method:** STRIDE per element, scored with a likelihood × impact matrix (1–5) and a DREAD-style justification per threat. The full scored matrix is the standalone document `04-risk-matrix.md`; §3 here carries the same scores so the two documents agree.

No threat below claims an attack that was executed unless the evidence column says so. "DEMONSTRATED" means it was run for real in A3/A4 and the evidence file is named. "REAL GAP" means the weakness is documented in the A3/A4 notes and was not fixed. "NOT ADDRESSED" means no control exists yet.

## 1. System in scope

The Campus Event Monitoring System (A4) plus the web-based binary exploit service (A3), as described in `01-SRD.md` §1–2. Deployment target: the team's own laptop in WSL Ubuntu (SRD assumption A-2). All runs are localhost-only with dummy data (SRD assumption A-1).

### 1.1 Data-flow diagram and trust boundaries

```
                          TRUST BOUNDARY 1: the laptop
  ┌──────────────────────────────────────────────────────────────────┐
  │                                                                  │
  │   [Campus service / sensor] ──(dummy events)──► [Kafka topic]   │
  │   [Campus service / sensor] ──(dummy events)──► [Pulsar topic]  │
  │                                                                  │
  │   [Kafka consumer] ──► [Redis: latest status] ◄── [Pulsar       │
  │    consumer]                          ▲                          │
  │                                       │ read                     │
  │                               [Monitoring view]                  │
  │                                                                  │
  │   ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─  │
  │   TRUST BOUNDARY 2: web input → native code                      │
  │                                                                  │
  │   [Web user] ──HTTP──► [Flask greet service] ──exec──► [C helper │
  │    binary] ──writes──► [/tmp/pwned.txt in the vulnerable build]  │
  │                                                                  │
  │   ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─  │
  │   TRUST BOUNDARY 3: operators → platform                         │
  │                                                                  │
  │   [Operators] ──► [GitHub Actions CI] ──► [Docker / K8s]         │
  │   [Operators] ──► [Terraform + Vault] ──► [Prometheus/Grafana/   │
  │    Falco] ──► [SIEM handoff spec — QRadar documented-as-design]  │
  │                                                                  │
  └──────────────────────────────────────────────────────────────────┘
        ▲
        │  NOTHING crosses this line in the lab:
        │  every service binds 127.0.0.1 (SR-01).
        │  An attacker on another machine cannot reach any of it.
  [Internet / attacker — outside the boundary]
```

Three things follow from the diagram:

1. **Boundary 1 is the only thing containing S-01, S-02 and E-03 right now.** The brokers have no authentication, so if anything ever listens on a real network address, anyone who can reach the port owns the topics. In the lab the localhost bind is the whole defence, and the risk scores in §3 reflect that.
2. **Boundary 2 is where the demonstrated exploit lives.** The web request is untrusted input; the C binary is memory-unsafe code. Every control on that path (web allow-list, binary length check, canary, PIE/ASLR, removal of `win()`) is there because one missing layer lets the exploit through.
3. **Boundary 3 does not exist yet as a running system.** There is no CI pipeline, no Vault, no Kubernetes cluster and no SIEM in this repo today — so T-05 (pipeline tampering) is scored on the design, not on a running system.

### 1.2 Assets

| Asset | Why it matters |
| --- | --- |
| Event stream (Kafka/Pulsar topics) | The system's data; fake events in it make the monitoring view lie |
| Redis latest-status store | What the monitoring view shows; direct writes bypass all validation |
| C helper binary + flag file | The red-team target; the exploit proves code execution from a web request |
| Container images and IaC | A tampered image or pipeline deploys a backdoored service |
| Secrets (Redis password, future SCRAM/JWT/Vault material) | Plaintext secrets were already a known failure in an earlier project |
| Audit logs | The only way to prove afterwards who did what |

## 2. STRIDE analysis

### Spoofing

| # | Threat | Component | Evidence / status |
| --- | --- | --- | --- |
| S-01 | Unauthenticated client publishes to / reads from Kafka topics | Kafka 3.8.0, PLAINTEXT, no auth, no ACLs | REAL GAP, documented in A4 security-notes §1/§3. Mitigation (SCRAM + ACLs, SR-09) is Phase 3/5 work. Contained in the lab only by the 127.0.0.1 bind. |
| S-02 | Unauthenticated client uses Pulsar admin + pub/sub | Pulsar 3.3.2 standalone, auth disabled | REAL GAP, documented in A4 security-notes §1/§3. Mitigation (TLS + JWT, SR-09) is Phase 3/5 work. Contained in the lab only by the 127.0.0.1 bind. |
| S-03 | Unauthenticated client reads/overwrites all Redis keys | Redis, no password by default | MITIGATED in lab: `--requirepass` + `protected-mode yes`, verified NOAUTH/WRONGPASS/PONG in `reports/evidence-a4/01-redis-start.txt`. To be moved to Vault in Phase 5 (SR-12). |
| S-04 | Attacker impersonates a campus service and injects fake events | Event producers | PARTIALLY MITIGATED: consumers validate allow-list + size (A4 evidence 11); no producer authentication yet (SR-09). |
| S-05 | Attacker impersonates a user to the web service | Greet service | NOT ADDRESSED: no auth on the Flask service (brief §5 item 1: OAuth2/OIDC + JWT — SR-11, Phase 3 work). |

### Tampering

| # | Threat | Component | Evidence / status |
| --- | --- | --- | --- |
| T-01 | Attacker tampers with event payloads in transit | Kafka/Pulsar (PLAINTEXT, no TLS) | REAL GAP (A4 security-notes §3). Mitigation: TLS 1.3 (SR-10), Phase 3/5. |
| T-02 | Attacker writes fake "latest status" directly to Redis | Redis | MITIGATED in lab by auth + localhost-only bind (`reports/evidence-a4/01-redis-start.txt`, `11-security.txt`). |
| T-03 | Attacker overwrites the flag file / helper binary output | Greet service | DEMONSTRATED: exploit wrote `/tmp/pwned.txt` via the overflow (`reports/evidence-a3/pwned.txt`). Mitigated by the hardened rebuild + web checks (`reports/evidence-a3/exploit-hardened-fail.txt`). |
| T-04 | Attacker tampers with a container image | Docker images | NOT ADDRESSED: no image signing / Trivy scan yet (SR-19, Phase 4/6). |
| T-05 | Attacker tampers with IaC / pipeline to deploy a backdoored service | Terraform, CI/CD | NOT ADDRESSED: no IaC or pipeline exists yet (Phases 5–6, SR-13/SR-19). |

### Repudiation

| # | Threat | Component | Evidence / status |
| --- | --- | --- | --- |
| R-01 | No audit trail of who published / consumed / changed topics or ACLs | Kafka, Pulsar, Redis | REAL GAP (A4 security-notes §4.2 proposes SIEM audit logging — not built). Mitigation: audit logs → SIEM handoff (SR-17), Phase 6. |
| R-02 | No audit trail of exploit attempts against the web service | Greet service | NOT ADDRESSED: Flask logs exist (`reports/evidence-a3/flask-vuln.log`) but there is no alerting. Mitigation: Falco + SIEM handoff (SR-14/SR-17), Phase 6. |

### Information disclosure

| # | Threat | Component | Evidence / status |
| --- | --- | --- | --- |
| I-01 | Format-string bug leaks stack data through the web response | C helper `echo_msg()` | DEMONSTRATED as a bug class in A3 (CWE-134); the hardened binary prints `%x %x` literally (`reports/evidence-a3/nonroot-run.txt`). |
| I-02 | Event stream readable by anyone on the network | Kafka/Pulsar PLAINTEXT | REAL GAP (same as S-01/S-02). Mitigation: TLS + auth (SR-09/SR-10). |
| I-03 | Secrets in plain `.env` files / submitted files | Deployment configs | MITIGATED in A3/A4: passwords only in `lab/.env` (mode 600, never submitted); grep-verified no real password in submitted files (`reports/evidence-a4/11-security.txt`). To be replaced by Vault in Phase 5 (SR-12). |
| I-04 | Container / host information leaked via verbose errors | Flask wrapper | **ASSESSED in Phase 1 (this document).** What was checked: the Flask service runs with the default error handling; no stack trace or host detail was observed in any A3 evidence run — the hardened re-test returns a plain `400 "Input too long (max 32 characters)."` (`reports/evidence-a3/exploit-hardened-fail.txt`), and the vulnerable run returns the flag only because the exploit succeeded, not because an error page leaked it. Residual risk is low but real: Flask's default 500 page and any future debug setting would expose tracebacks, and the binary's own error strings ("Error: name too long") reveal internal limits. Mitigation (SR-16, Phase 3 pentest): generic error responses to the client, full detail only in server-side logs, and an explicit check that debug mode is off in every deployment. Scored in §3 (L2 × I2 = 4). |

### Denial of service

| # | Threat | Component | Evidence / status |
| --- | --- | --- | --- |
| D-01 | Oversized event payloads exhaust consumer / Redis memory | Event pipeline | PARTIALLY MITIGATED: 4 KB payload limit (A4 `events.py`). No rate limiting yet (SR-18, Phase 3). |
| D-02 | Oversized input exhausts / crashes the helper binary | Greet service | MITIGATED: 32-char web limit + 63-char binary limit + canary (A3). |
| D-03 | Broker / Redis DoS | Kafka, Pulsar, Redis | NOT TESTED: A4 explicitly did no DoS testing (the assignment forbade it; A4 security-notes §3). Phase 3 decision: run a controlled availability test on the team's own laptop, localhost only, to confirm the limits in SR-18 hold under repeated oversized input. No test against any shared or external service, ever. |

### Elevation of privilege

| # | Threat | Component | Evidence / status |
| --- | --- | --- | --- |
| E-01 | Stack buffer overflow → control of return address → `win()` / code execution via web request | C helper `greet()` | DEMONSTRATED: HTTP 200, `flag{stack_overflow_via_http}`, offset 72, win() at 0x4011a6 (`reports/evidence-a3/exploit-http-success.txt`). Mitigated in the hardened build (A3 mitigations §1–4). This is the red-team centerpiece for the 26 Dec demo. |
| E-02 | Container escape / privilege gain from a compromised service container | Docker/K8s | NOT ADDRESSED: Dockerfile designed non-root + read-only + `--cap-drop=ALL` (A3) but never executed; no K8s Pod Security Standards yet (SR-08/SR-20, Phase 4). |
| E-03 | Attacker creates/deletes topics, changes ACLs, runs Pulsar admin commands | Kafka/Pulsar | REAL GAP (same as S-01/S-02): no auth means full admin from the network if reachable. Contained in the lab only by the localhost-only bind. |

## 3. Risk summary — scored

Scoring: **Risk = Likelihood (1–5) × Impact (1–5)**. The DREAD-style justification for each row is in `04-risk-matrix.md`; the scores here are identical to that document. Likelihood is judged for the lab as it stands today (localhost-only, dummy data, two-person team), not for a production deployment — that is why the unauthenticated brokers score 12 instead of 20: they are a real gap, but the bind contains them until the deployment changes.

| Rank | Threat | L × I | Risk | Why it ranks here |
| --- | --- | --- | --- | --- |
| 1 | E-01 — stack overflow → code execution via web | 4 × 5 | **20** | Demonstrated end-to-end. The vulnerable build is kept on purpose as the red-team target, so the risk is live by design until the demo switches to the hardened build. |
| 2 | S-01 — unauthenticated Kafka access | 3 × 4 | 12 | Real gap; any local process can publish/read. Contained only by the bind. |
| 2 | S-02 — unauthenticated Pulsar access | 3 × 4 | 12 | Same as S-01, plus admin commands. |
| 2 | E-03 — unauthenticated broker admin | 3 × 4 | 12 | Same root cause as S-01/S-02; full topic/ACL control if reachable. |
| 2 | T-01 — event tampering in transit | 3 × 4 | 12 | PLAINTEXT stream; a fake event makes the monitoring view lie. |
| 2 | I-02 — event stream readable on the network | 3 × 4 | 12 | Same root cause as T-01. |
| 6 | E-02 — container escape / privilege gain | 2 × 5 | 10 | Impact is full host compromise; likelihood is low in the lab because the containers have never run. Rises the moment Phase 4 executes them. |
| 7 | S-05 — impersonation at the web service | 3 × 3 | 9 | No auth at all on the Flask service; limited by the service doing almost nothing privileged today. |
| 7 | R-01 — no broker audit trail | 3 × 3 | 9 | An attacker probing the brokers is silent; the SIEM story depends on fixing this. |
| 7 | R-02 — no audit trail of exploit attempts | 3 × 3 | 9 | Same, for the web service; only the raw Flask log exists. |
| 10 | T-04 — container image tampering | 2 × 4 | 8 | No signing or scanning; likelihood low while images are built by hand on one laptop. |
| 10 | T-05 — IaC / pipeline tampering | 2 × 4 | 8 | No pipeline exists yet, so there is nothing to tamper with — the risk appears when Phase 5/6 builds it. |
| 12 | I-01 — format-string stack leak | 2 × 3 | 6 | Demonstrated bug class, fixed in the hardened build; residual risk is a regression or a second format-string site. |
| 12 | S-04 — fake events from a spoofed producer | 2 × 3 | 6 | Validation blocks bad payloads, but a well-formed fake event still gets in without producer auth. |
| 12 | D-01 — oversized events exhaust memory | 2 × 3 | 6 | 4 KB limit holds; no rate limiting, so repeated valid-size events are untested. |
| 12 | D-03 — broker / Redis DoS | 2 × 3 | 6 | Never tested; single-node brokers with no replication. |
| 12 | I-03 — secrets in plain files | 2 × 3 | 6 | Mitigated by the mode-600 `.env` that is never submitted; one accidental commit is all it takes. |
| 17 | I-04 — verbose errors leak host info | 2 × 2 | 4 | Assessed in Phase 1 (§2, I-04): no leak observed in evidence; Flask defaults and debug settings are the remaining exposure. |
| 17 | T-03 — flag file / binary output overwritten | 1 × 4 | 4 | Demonstrated, then fixed; residual risk needs the vulnerable build to be reachable, which it is only during the demo. |
| 17 | S-03 — unauthenticated Redis access | 1 × 4 | 4 | Mitigated by `--requirepass` + protected mode; residual risk is a misconfigured restart. |
| 20 | D-02 — oversized input crashes the helper | 1 × 3 | 3 | Three layers (web limit, binary limit, canary) all hold. |
| 20 | T-02 — fake status written directly to Redis | 1 × 3 | 3 | Same mitigation as S-03. |

Priority order for the build, carried into the plan:

1. **E-01** — keep the vulnerable binary as the red-team target and the hardened binary as the blue-team fix; the demo proves the contrast live.
2. **S-01 / S-02 / E-03** — unauthenticated brokers; the single biggest gap between the A4 lab and the brief's requirements (SR-09, Phase 3/5).
3. **T-01 / I-02** — no TLS on the event stream (SR-10, Phase 3/5).
4. **E-02** — container hardening designed but never executed; Phase 4 must run it, not just write it (SR-08/SR-20).
5. **R-01 / R-02** — no audit trail; the SIEM handoff and the Falco rules depend on it (SR-14/SR-17, Phase 6).

## 4. Controls already proven vs still to build

Proven (evidence on disk): web input limits, binary length checks, compiler hardening, Redis auth, localhost-only binds, event validation, SETNX dedup, consumer restart / duplicate / redelivery behaviour.

Designed only (never executed): hardened Dockerfile, Docker Compose topology, Semgrep SAST sketch, Falco rule sketch (both in `docs/A3-integration-final-lab-notes.md`).

Not started: OAuth2/OIDC + JWT, TLS 1.3, Vault, Terraform, K8s manifests + policies, CI/CD gates, Prometheus/Grafana, Falco deployment, QRadar (documented-as-design only — no access exists), AI/ML model, API pentest.

## 5. Sources

- Brief: `~/workspace/user/files/SSD_Lab_Final_Project_Fall_2026.doc` (§4 domains, §5 requirements, §6 Phase 1).
- A3: `reports/evidence-a3/`, `docs/A3-mitigations.md`, `docs/A3-integration-final-lab-notes.md`.
- A4: `reports/evidence-a4/`, `docs/A4-security-notes.md`.
- Companion Phase 1 documents: `01-SRD.md`, `03-framework-mapping.md`, `04-risk-matrix.md`.
