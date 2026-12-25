# Security Requirements Document (SRD) — DRAFT

**Project:** End-to-End Secure Cloud-Native DevSecOps Platform
**Course:** CYC386 Secure Software Design & Development, Fall 2026
**Instructor:** Engr. Muhammad Ahmad Nawaz
**Status:** DRAFT — outline only, prepared 21 December 2026 for Phase 1
(brief §6). Not a finished SRD. Sections marked [TO FILL] need facts only
the team can supply.

## 1. Purpose and scope

[TO FILL — one paragraph: what system this SRD covers.]

The platform is the Final Lab Project defined in the brief
(`~/workspace/user/files/SSD_Lab_Final_Project_Fall_2026.doc`): a
containerised, event-driven microservices application on Docker and
Kubernetes, with Apache Kafka and/or Apache Pulsar event streaming, Redis
caching, Terraform + HashiCorp Vault infrastructure, and Prometheus /
Grafana / Falco / IBM QRadar monitoring, defended live on 26 December 2026
(brief §1, §4, §6 Phase 7).

**Topic focus — TO CONFIRM.** The brief allows a broad platform; the team
must pick the concrete application the platform serves. The recommended
focus, because working code and verified evidence already exist for it, is:

> **Campus Event Monitoring System** (from CYC386 Assignment 4) as the
> application, extended with the **web-based binary exploit service**
> (from CYC386 Assignment 3) as a deliberately vulnerable-then-hardened
> component that the red team attacks and the blue team defends.

If the team picks a different application, Sections 2–5 below must be
rewritten for it.

## 2. System overview (reused components — verified)

| Component | What it is | Source | Verified state |
| --- | --- | --- | --- |
| Greet service | Flask wrapper passing HTTP input to a C helper binary | A3 `src/binary-exploit/app.py`, `vuln.c`, `vuln_fixed.c` | Run for real; exploit HTTP 200 + flag, hardened run HTTP 400 (`reports/evidence-a3/`) |
| Event producers/consumers | Python Kafka + Pulsar producers/consumers, Redis latest-status store, monitoring view | A4 `src/event-streaming/*.py` | Run for real; 12 Kafka events, 10 Pulsar events, restart/duplicate/redelivery tests passed (`reports/evidence-a4/`) |
| Deployment topology | Kafka 3.8.0 KRaft, Pulsar 3.3.2, Redis 7.4, localhost-only, internal network | A4 `docker/docker-compose.yml` | Design only — never executed; same topology ran with local binaries |
| Hardened image | Multi-stage Dockerfile, non-root user, read-only FS, no capabilities | A3 `docker/greet-service/Dockerfile` | Design only — never executed |

## 3. Stakeholders and roles [TO FILL]

Team is 3–4 members (brief §2). Suggested roles: Lead Developer, Security
Analyst, DevSecOps Engineer, Red/Blue Team Professional.

| Role | Name | Registration |
| --- | --- | --- |
| Lead Developer (proposed) | Zohaib Ahmad Tariq | FA23-BCT-054 |
| Security Analyst (proposed) | Muhammad Naeem | FA23-BCT-027 |
| DevSecOps Engineer | [TO FILL — confirm member or leave unfilled] | — |
| Red/Blue Team Professional | [TO FILL — confirm member or leave unfilled] | — |

## 4. Security requirements (OWASP ASVS — to be mapped in full)

The brief requires mapping to OWASP ASVS, NIST CSF, MITRE ATT&CK, SABSA,
ISO/IEC 27034 and CSA CCM (brief §3 item 2, §6 Phase 1). The table below
is a STARTER drawn only from what A3/A4 already proved or already flagged
as missing. It is not a complete ASVS mapping — completing it is Phase 1
work for 22 December.

| ID | Requirement | Source in prior work | Status |
| --- | --- | --- | --- |
| SR-01 | All services bind 127.0.0.1 (lab) / private network only; no public exposure | A4 security-notes §2.1, verified in evidence 11 | DONE (lab); to be re-proven in K8s via NetworkPolicies |
| SR-02 | Redis requires authentication; passwords never in submitted files | A4 security-notes §2.2–2.3, verified in evidence 01 | DONE (lab); move to Vault in Phase 5 |
| SR-03 | Event payloads validated (allow-list + 4 KB size limit); invalid events never stored | A4 `src/event-streaming/events.py`, verified in evidence 11 | DONE |
| SR-04 | Duplicate events de-duplicated (SETNX, 1 h expiry) | A4 security-notes §2.6, verified in evidence 05 | DONE |
| SR-05 | Web input to native code: length limit (32 chars) + character allow-list, HTTP 400 on violation | A3 mitigations §5, verified in evidence `exploit-hardened-fail.txt` | DONE |
| SR-06 | Native code: no `strcpy`/`sprintf`/`gets`; `printf` never takes user input as format string | A3 mitigations §2–3, verified by checksec + runtime | DONE (for this binary) |
| SR-07 | Compiler hardening: `-fstack-protector-strong -D_FORTIFY_SOURCE=2 -fPIE -pie -Wl,-z,relro,-z,now` | A3 mitigations §1, verified in `checksec-hardened.txt` | DONE (for this binary) |
| SR-08 | Containers run non-root, read-only root FS, all capabilities dropped | A3 Dockerfile | DESIGNED ONLY — never executed |
| SR-09 | Kafka: SASL_SSL (SCRAM) + ACLs; Pulsar: TLS + JWT auth | A4 security-notes §3 (stated as missing) | NOT DONE — Phase 3/5 work |
| SR-10 | TLS 1.3 in transit, AES-256 at rest, key rotation | Brief §5 item 2 | NOT DONE |
| SR-11 | OAuth2/OIDC + JWT + RBAC/ABAC + OPA policies; secure Redis sessions | Brief §5 item 1 | NOT DONE |
| SR-12 | Secrets in Vault (dynamic secrets), never in `.env` files | Brief §5 item 4; A4 security-notes §4.1 | NOT DONE |
| SR-13 | SAST (SonarQube + CodeQL), DAST (ZAP), Trivy image scan in CI, failing the build | Brief §5 item 10, §6 Phase 6 | NOT DONE (Semgrep sketch only, in A3 integration notes) |
| SR-14 | Runtime detection: Falco rules on web-reachable binaries; alerts to QRadar | Brief §5 items 11–12; A3 integration notes Control 2 | NOT DONE (sketch only) |
| SR-15 | AI/ML anomaly detection on metrics/logs | Brief §5 item 12 | NOT DONE (no model, no data) |
| SR-16 | API pentesting of every exposed endpoint | Brief §5 item 10 | NOT DONE |

## 5. Framework mapping [TO FILL — Phase 1 work]

Required by brief §6 Phase 1: map the requirements above to NIST CSF,
OWASP ASVS, MITRE ATT&CK, SABSA, ISO/IEC 27034, CSA CCM. Table skeleton:

| Requirement | NIST CSF | OWASP ASVS | MITRE ATT&CK | SABSA | ISO/IEC 27034 | CSA CCM |
| --- | --- | --- | --- | --- | --- | --- |
| SR-01 … SR-16 | [TO FILL] | [TO FILL] | [TO FILL] | [TO FILL] | [TO FILL] | [TO FILL] |

## 6. Assumptions and constraints

- All lab runs are on the authors' own machines, 127.0.0.1 only, dummy
  data only (established in A3 and A4 reports).
- Docker was NOT available on the A3/A4 lab machine; the Final Lab build
  must confirm where Docker/Kubernetes will actually run (own laptop WSL,
  as used for CSC418, is the proven route) before Phase 4 is planned.
- No IBM QRadar access exists here (see `../monitor/README.md`).
- No AI/ML model, dataset, or evaluation exists yet.
- Demo date 26 Dec 2026; submission 25 Dec 2026, 11:59 PM PKT (brief §2, §6).

## 7. Open items (carried to the Kickoff Plan)

1. Confirm team members and roles (§3).
2. Confirm the topic focus (§1).
3. Decide QRadar: real access, or documented-as-design.
4. Decide the deployment target for Docker/Kubernetes (laptop WSL vs other).
5. Complete the framework mapping table (§5).
