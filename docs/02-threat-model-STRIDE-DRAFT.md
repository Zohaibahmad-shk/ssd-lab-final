# Threat Model — STRIDE Draft

**Project:** End-to-End Secure Cloud-Native DevSecOps Platform (CYC386 Lab Final)
**Status:** DRAFT — prepared 21 December 2026 for Phase 1 (brief §6).
Built only from the brief and from verified A3/A4 systems. No threat below
claims an attack that was executed unless the evidence column says so.
[TO FILL] items need team input.

## 1. System in scope

The Campus Event Monitoring System (A4) plus the web-based binary exploit
service (A3), as described in `01-SRD-DRAFT.md` §1–2. Trust boundaries:

```
[Internet / attacker] --X--> [not exposed: everything binds 127.0.0.1 in the lab]
[Campus services / sensors] --> [Kafka / Pulsar topics] --> [Consumers] --> [Redis]
[Web user] --> [Flask greet service] --> [C helper binary]
[Operators] --> [CI/CD, Vault, monitoring]
```

[TO FILL — deployment target for the demo: laptop WSL / Minikube / other.
The boundary diagram changes with it.]

## 2. STRIDE analysis

### Spoofing

| # | Threat | Component | Evidence / status |
| --- | --- | --- | --- |
| S-01 | Unauthenticated client publishes to / reads from Kafka topics | Kafka 3.8.0, PLAINTEXT, no auth, no ACLs | REAL GAP, documented in A4 security-notes §1/§3. Mitigation (SCRAM + ACLs) is Phase 3/5 work. |
| S-02 | Unauthenticated client uses Pulsar admin + pub/sub | Pulsar 3.3.2 standalone, auth disabled | REAL GAP, documented in A4 security-notes §1/§3. Mitigation (TLS + JWT) is Phase 3/5 work. |
| S-03 | Unauthenticated client reads/overwrites all Redis keys | Redis, no password by default | MITIGATED in lab: `--requirepass` + `protected-mode yes`, verified NOAUTH/WRONGPASS/PONG in evidence 01. To be moved to Vault in Phase 5. |
| S-04 | Attacker impersonates a campus service and injects fake events | Event producers | PARTIALLY MITIGATED: consumers validate allow-list + size (A4 evidence 11); no producer authentication yet. |
| S-05 | Attacker impersonates a user to the web service | Greet service | NOT ADDRESSED: no auth on the Flask service (brief §5 item 1: OAuth2/OIDC + JWT — Phase 3 work). |

### Tampering

| # | Threat | Component | Evidence / status |
| --- | --- | --- | --- |
| T-01 | Attacker tampers with event payloads in transit | Kafka/Pulsar (PLAINTEXT, no TLS) | REAL GAP (A4 security-notes §3). Mitigation: TLS 1.3, Phase 3/5. |
| T-02 | Attacker writes fake "latest status" directly to Redis | Redis | MITIGATED in lab by auth + localhost-only bind (evidence 01, 11). |
| T-03 | Attacker overwrites the flag file / helper binary output | Greet service | DEMONSTRATED: exploit wrote `/tmp/pwned.txt` via the overflow (A3 evidence `pwned.txt`). Mitigated by the hardened rebuild + web checks (A3 evidence `exploit-hardened-fail.txt`). |
| T-04 | Attacker tampers with a container image | Docker images | NOT ADDRESSED: no image signing / Trivy scan yet (Phase 6). |
| T-05 | Attacker tampers with IaC / pipeline to deploy a backdoored service | Terraform, CI/CD | NOT ADDRESSED: no IaC or pipeline exists yet (Phases 5–6). |

### Repudiation

| # | Threat | Component | Evidence / status |
| --- | --- | --- | --- |
| R-01 | No audit trail of who published / consumed / changed topics or ACLs | Kafka, Pulsar, Redis | REAL GAP (A4 security-notes §4.2 proposes SIEM audit logging — not built). Mitigation: audit logs → QRadar, Phase 6. |
| R-02 | No audit trail of exploit attempts against the web service | Greet service | NOT ADDRESSED: Flask logs exist (`flask-vuln.log`) but no alerting. Mitigation: Falco + QRadar, Phase 6. |

### Information disclosure

| # | Threat | Component | Evidence / status |
| --- | --- | --- | --- |
| I-01 | Format-string bug leaks stack data through the web response | C helper `echo_msg()` | DEMONSTRATED as a bug class in A3 (CWE-134); the hardened binary prints `%x %x` literally (A3 evidence `nonroot-run.txt`). |
| I-02 | Event stream readable by anyone on the network | Kafka/Pulsar PLAINTEXT | REAL GAP (same as S-01/S-02). Mitigation: TLS + auth. |
| I-03 | Secrets in plain `.env` files / submitted files | Deployment configs | MITIGATED in A3/A4: passwords only in `lab/.env` (mode 600, never submitted); grep-verified no real password in submitted files (A4 evidence 11). To be replaced by Vault in Phase 5. |
| I-04 | Container / host information leaked via verbose errors | Flask wrapper | NOT ASSESSED — [TO FILL in Phase 3 testing]. |

### Denial of service

| # | Threat | Component | Evidence / status |
| --- | --- | --- | --- |
| D-01 | Oversized event payloads exhaust consumer / Redis memory | Event pipeline | PARTIALLY MITIGATED: 4 KB payload limit (A4 `events.py`). No rate limiting yet. |
| D-02 | Oversized input exhausts / crashes the helper binary | Greet service | MITIGATED: 32-char web limit + 63-char binary limit + canary (A3). |
| D-03 | Broker / Redis DoS | Kafka, Pulsar, Redis | NOT TESTED: A4 explicitly did no DoS testing (assignment forbade it; A4 security-notes §3). [TO FILL — decide whether the Final Lab demo includes a controlled availability test; if so, scope it in Phase 3.] |

### Elevation of privilege

| # | Threat | Component | Evidence / status |
| --- | --- | --- | --- |
| E-01 | Stack buffer overflow → control of return address → `win()` / code execution via web request | C helper `greet()` | DEMONSTRATED: HTTP 200, `flag{stack_overflow_via_http}`, offset 72, win() at 0x4011a6 (A3 evidence `exploit-http-success.txt`). Mitigated in the hardened build (A3 mitigations §1–4). This is the red-team centerpiece for the 26 Dec demo. |
| E-02 | Container escape / privilege gain from a compromised service container | Docker/K8s | NOT ADDRESSED: Dockerfile designed non-root + read-only + `--cap-drop=ALL` (A3) but never executed; no K8s Pod Security Standards yet (Phase 4). |
| E-03 | Attacker creates/deletes topics, changes ACLs, runs Pulsar admin commands | Kafka/Pulsar | REAL GAP (same as S-01/S-02): no auth means full admin from the network if reachable. Contained in the lab only by the localhost-only bind. |

## 3. Risk summary (DRAFT — no DREAD scores assigned yet)

[TO FILL — score each threat on DREAD or a risk matrix in Phase 1, 22 Dec.
Do not present unscored rows as a finished risk matrix.]

Highest-priority items carried into the build plan:
1. **E-01** — the demonstrated exploit; keep the vulnerable binary as the
   red-team target and the hardened binary as the blue-team fix.
2. **S-01 / S-02 / E-03** — unauthenticated brokers; the single biggest
   gap between the A4 lab and the brief's requirements.
3. **T-01 / I-02** — no TLS on the event stream.
4. **E-02** — container hardening designed but never executed.
5. **R-01 / R-02** — no audit trail; the SIEM story depends on it.

## 4. Controls already proven vs still to build

Proven (evidence on disk): web input limits, binary length checks, compiler
hardening, Redis auth, localhost-only binds, event validation, SETNX dedup,
consumer restart / duplicate / redelivery behaviour.

Designed only (never executed): hardened Dockerfile, Docker Compose
topology, Semgrep SAST sketch, Falco rule sketch (both in
`A3-integration-final-lab-notes.md`).

Not started: OAuth2/OIDC + JWT, TLS 1.3, Vault, Terraform, K8s manifests +
policies, CI/CD gates, Prometheus/Grafana, Falco deployment, QRadar, AI/ML
model, API pentest.

## 5. Sources

- Brief: `~/workspace/user/files/SSD_Lab_Final_Project_Fall_2026.doc`
  (§4 domains, §5 requirements, §6 Phase 1).
- A3: `reports/evidence-a3/`, `docs/A3-mitigations.md`,
  `docs/A3-integration-final-lab-notes.md`.
- A4: `reports/evidence-a4/`, `docs/A4-security-notes.md`.
