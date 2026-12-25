# Security Requirements Document (SRD)

**Project:** End-to-End Secure Cloud-Native DevSecOps Platform — Campus Event Monitoring System
**Course:** CYC386 Secure Software Design & Development, Fall 2026
**Instructor:** Engr. Muhammad Ahmad Nawaz
**Team:** Zohaib Ahmad Tariq (FA23-BCT-054) — Lead Developer; Muhammad Naeem (FA23-BCT-027) — Security Analyst
**Version:** 1.0 — 23 December 2026
**Status:** FINAL for Phase 1 (brief §6). Replaces `01-SRD-DRAFT.md`, which is kept untouched as the working draft.
**Scope of this document:** Phase 1 only — requirements and threat modelling (10% of the lab final grade, brief §7). Implementation, containerisation, IaC, CI/CD and monitoring are Phases 2–6 and are referenced here only as the phase that will address each requirement.

## 1. Purpose and scope

This SRD states the security requirements for the system the team will build, deploy, secure and defend in the CYC386 Lab Final. The system is the **Campus Event Monitoring System** from Assignment 4 — an event-driven application that takes campus events from producers, streams them through Apache Kafka and Apache Pulsar, and keeps the latest status of each event in Redis — extended with the **web-based binary exploit service** from Assignment 3: a Flask wrapper that passes HTTP input to a C helper binary. The A3 service is the deliberately vulnerable-then-hardened component: the red team attacks the vulnerable build and the blue team defends with the hardened build during the live defence on 26 December 2026 (brief §1, §4, §6 Phase 7).

The SRD covers the whole platform the brief asks for: the application services, the event streaming and caching layer, the container and Kubernetes deployment, the Terraform + Vault infrastructure, the GitHub Actions CI/CD pipeline, and the Prometheus / Grafana / Falco monitoring chain. IBM QRadar is covered as **documented-as-design only** — no IBM QRadar access exists for this team, so no QRadar deployment is claimed anywhere in this document (see §7, assumption A-4).

Every requirement in §5 carries a status. **DONE** means it was implemented and run for real in A3 or A4 and the evidence file is named. **DESIGNED-ONLY** means the design exists on paper but was never executed. **NOT DONE** means no implementation exists yet and the phase that will do the work is named. Nothing in this document is presented as run or executed unless the evidence column says so.

## 2. System overview

### 2.1 Components reused from Assignment 3 and Assignment 4

| Component | What it is | Source | Verified state |
| --- | --- | --- | --- |
| Greet service | Flask wrapper passing HTTP input to a C helper binary | A3 `src/binary-exploit/app.py`, `vuln.c`, `vuln_fixed.c` | Run for real; exploit HTTP 200 + flag, hardened run HTTP 400 (`reports/evidence-a3/exploit-http-success.txt`, `reports/evidence-a3/exploit-hardened-fail.txt`) |
| Event producers / consumers | Python Kafka + Pulsar producers/consumers, Redis latest-status store, monitoring view | A4 `src/event-streaming/*.py` | Run for real; 12 Kafka events, 10 Pulsar events, restart / duplicate / redelivery tests passed (`reports/evidence-a4/03-kafka-producer.txt`, `07-pulsar-producer.txt`, `04-kafka-consumer-restart.txt`, `05-kafka-duplicate.txt`, `09-pulsar-redelivery.txt`) |
| Deployment topology | Kafka 3.8.0 KRaft, Pulsar 3.3.2, Redis 7.4, localhost-only, internal network | A4 `docker/docker-compose.yml` | DESIGNED-ONLY — never executed; the same topology ran with local binaries |
| Hardened image | Multi-stage Dockerfile, non-root user, read-only filesystem, no capabilities | A3 `docker/greet-service/Dockerfile` | DESIGNED-ONLY — never executed |

### 2.2 What the platform adds (Phases 2–6)

Kubernetes manifests and Helm charts, NetworkPolicies and Pod Security Standards, Terraform infrastructure, HashiCorp Vault for secrets, a GitHub Actions pipeline with SonarQube, CodeQL, Trivy and OWASP ZAP gates, Prometheus + Grafana + Loki observability, Falco runtime rules, and a small evaluated AI/ML anomaly-detection prototype. None of these exist yet; each is tied to a requirement and a phase in §5.

## 3. Stakeholders and roles

The brief suggests a team of 3–4 with four roles (brief §2). This team has **two members**, so each member covers two roles. The split below is fixed for the whole project.

| Role | Name | Registration | Covers |
| --- | --- | --- | --- |
| Lead Developer | Zohaib Ahmad Tariq | FA23-BCT-054 | Secure coding, memory safety, Docker, web-based binary exploit, Kubernetes manifests |
| Security Analyst | Muhammad Naeem | FA23-BCT-027 | Threat modelling, API pentesting, AI/ML prototype, red-teaming |
| DevSecOps Engineer | Zohaib Ahmad Tariq | FA23-BCT-054 | Terraform, Vault, GitHub Actions pipeline, observability |
| Red/Blue Team Professional | Muhammad Naeem | FA23-BCT-027 | Red-team attack runs, blue-team defence, live demo on 26 Dec 2026 |

Other stakeholders: Engr. Muhammad Ahmad Nawaz (instructor and examiner, owns the brief and the rubric); COMSATS University Islamabad (the lab and the LMS submission route). There are no real end users and no real campus data — all events in every lab run are dummy data generated by the team's own producers.

## 4. Definitions

- **Lab:** the team's own laptop, WSL Ubuntu, all services bound to 127.0.0.1, dummy data only. Every A3/A4 run so far happened in this setting.
- **DONE / DESIGNED-ONLY / NOT DONE:** as defined in §1. A requirement marked DONE for the lab still has to be re-proven in Kubernetes in Phase 4 where the table says so — a localhost result does not automatically carry over to a cluster.
- **Evidence:** a file under `reports/evidence-a3/` or `reports/evidence-a4/` in this repo. A requirement that names an evidence file was verified by running it; anything else is marked as future work.

## 5. Security requirements

Requirements SR-01 to SR-08 come from controls already proven in A3/A4. SR-09 to SR-20 are the gaps the Final Lab has to close, taken from the brief §5 and from the limitations the A3/A4 reports stated plainly. The framework mapping for every requirement is in `03-framework-mapping.md`; the threats each requirement answers are in `02-threat-model-STRIDE.md`.

| ID | Requirement | Evidence / source | Status |
| --- | --- | --- | --- |
| SR-01 | All services bind 127.0.0.1 in the lab and a private network only; no service is exposed to the internet or to another machine | A4 security-notes §2.1; verified by `ss -tlnp` in `reports/evidence-a4/11-security.txt` | DONE (lab); to be re-proven in Kubernetes via NetworkPolicies in Phase 4 (SR-20) |
| SR-02 | Redis requires authentication; the password is never present in a submitted file | A4 security-notes §2.2–2.3; NOAUTH / WRONGPASS / PONG tested in `reports/evidence-a4/01-redis-start.txt` | DONE (lab); move the secret to Vault in Phase 5 (SR-12) |
| SR-03 | Event payloads are validated (allow-list for `event_type` and `status`, all fields present, 4 KB size limit); an invalid event is never stored | A4 `src/event-streaming/events.py`; validation tests in `reports/evidence-a4/11-security.txt` | DONE |
| SR-04 | Duplicate events are de-duplicated (Redis SETNX on `event_id`, 1-hour expiry) so an at-least-once redelivery is stored once | A4 security-notes §2.6; re-publish test in `reports/evidence-a4/05-kafka-duplicate.txt` | DONE |
| SR-05 | Web input to native code: name length limit 32 characters and character allow-list `[A-Za-z0-9 _.-]`; violations get HTTP 400 and the binary is never started | A3 mitigations §5; `reports/evidence-a3/exploit-hardened-fail.txt` | DONE |
| SR-06 | Native code: no `strcpy` / `strcat` / `sprintf` / `gets`; `printf` never takes user input as the format string; the `win()` backdoor function is removed | A3 mitigations §2–4; `src/vuln_fixed.c` | DONE (for this binary) |
| SR-07 | Compiler hardening on the C binary: `-O2 -fstack-protector-strong -D_FORTIFY_SOURCE=2 -fPIE -pie -Wl,-z,relro,-z,now` | A3 mitigations §1; `reports/evidence-a3/checksec-hardened.txt` (Full RELRO, canary, NX, PIE, FORTIFY, BIND_NOW) | DONE (for this binary) |
| SR-08 | Containers run as a non-root user, with a read-only root filesystem and all capabilities dropped | A3 `docker/greet-service/Dockerfile`; non-root part demonstrated locally as user `nobody` in `reports/evidence-a3/nonroot-run.txt` | DESIGNED-ONLY — the container was never executed (Docker was not available on the A3/A4 lab machine) |
| SR-09 | Kafka: SASL_SSL (SCRAM) authentication plus ACLs so each producer/consumer can only use its own topic. Pulsar: TLS plus JWT authentication for pub/sub and admin | A4 security-notes §3 (stated as missing) | NOT DONE — Phase 3/5 work |
| SR-10 | TLS 1.3 for all traffic in transit; AES-256 for data at rest; keys rotated on a schedule | Brief §5 item 2 | NOT DONE — Phase 3/5 work |
| SR-11 | OAuth2/OIDC + JWT + RBAC/ABAC + OPA policies for the web service and APIs; secure Redis sessions | Brief §5 item 1 | NOT DONE — Phase 3 work |
| SR-12 | Secrets live in HashiCorp Vault (dynamic secrets where possible), never in plain `.env` files or submitted files | Brief §5 item 4; A4 security-notes §4.1 | NOT DONE — Phase 5 work |
| SR-13 | SAST (SonarQube + CodeQL), DAST (OWASP ZAP) and Trivy image scanning run in CI and fail the build on findings; a Semgrep rule fails the build on banned APIs (`strcpy`, `strcat`, `sprintf`, `gets`, `printf` with a non-constant format string) | Brief §5 item 10, §6 Phase 6; Semgrep sketch in `docs/A3-integration-final-lab-notes.md` | NOT DONE — Phase 6 work (Semgrep sketch only) |
| SR-14 | Runtime detection: Falco rules fire on a web-reachable binary started with an over-long argument or writing to `/tmp/pwned.txt`-style paths; alerts go to the SIEM | Brief §5 items 11–12; Falco sketch in `docs/A3-integration-final-lab-notes.md` | NOT DONE — Phase 6 work (sketch only) |
| SR-15 | AI/ML anomaly detection on metrics and logs, as a small evaluated prototype (scikit-learn), with its precision/recall measured on lab data and reported honestly | Brief §5 item 12 | NOT DONE — no model, no dataset, no evaluation exists yet |
| SR-16 | API pentesting of every exposed endpoint, with findings written up and re-tested after fixes | Brief §5 item 10 | NOT DONE — Phase 3 work |
| SR-17 | Audit logging: broker and Redis audit events (failed logins, topic creation/deletion, ACL changes) and web-service exploit attempts are logged centrally and kept tamper-evident, so an attack is visible instead of silent | A4 security-notes §4.2; threats R-01/R-02 in `02-threat-model-STRIDE.md` | NOT DONE — Phase 6 work |
| SR-18 | Availability: rate limiting on the web service and the event pipeline; a controlled availability test on the team's own laptop (localhost only) to confirm the 4 KB / 32-char limits hold under repeated oversized input | Threats D-01/D-03 in `02-threat-model-STRIDE.md`; A4 did no DoS testing (the assignment forbade it) | NOT DONE — Phase 3 decision and test |
| SR-19 | Container image provenance: images are scanned with Trivy, signed, and only signed images are deployed; base images are pinned by digest | Brief §5 item 5; threat T-04 in `02-threat-model-STRIDE.md` | NOT DONE — Phase 4/6 work |
| SR-20 | Kubernetes network segmentation: NetworkPolicies that allow only the traffic each service needs (producers → brokers, consumers → brokers + Redis, web → binary), plus Pod Security Standards and RBAC | Brief §5 item 6; SR-01 restated for the cluster | NOT DONE — Phase 4 work |

### 5.1 Coverage

7 of 20 requirements are DONE in the lab (SR-01 to SR-07), 1 is DESIGNED-ONLY (SR-08), and 12 are NOT DONE. That is a working estimate of where the project stands at the end of Phase 1, not a grade. The NOT DONE set is exactly the Phase 3–6 build plan: broker authentication and TLS (Phase 3/5), identity and sessions (Phase 3), Vault (Phase 5), CI gates and pentesting (Phase 3/6), runtime detection and audit logging (Phase 6), the AI/ML prototype (Phase 6), and Kubernetes hardening (Phase 4).

## 6. Non-security requirements (short)

- The system runs on the team's own laptop in WSL Ubuntu (assumption A-2). Docker and Kubernetes run there; nothing is deployed to a cloud account.
- The demo on 26 December 2026 is live: the red team runs the A3 exploit against the vulnerable build, then the same exploit against the hardened build, and the blue team shows the Falco alert and the Grafana view. Both builds are kept in the repo so the contrast is real.
- All lab data is dummy data generated by the team's own producers. No real campus data, no real credentials, no real user accounts.

## 7. Assumptions and constraints

| # | Assumption / constraint | Effect |
| --- | --- | --- |
| A-1 | All lab runs are on the team's own machines, 127.0.0.1 only, dummy data only (established in A3 and A4). | Threats that need network reach (S-01, S-02, E-03) are contained in the lab by the bind, not by authentication — the risk scores in `04-risk-matrix.md` say so plainly. |
| A-2 | Deployment target is the student's own laptop in WSL Ubuntu (the route already proven for CSC418 Minikube work). Docker was not available on the A3/A4 lab machine; Phase 4 confirms Docker/Kubernetes actually run in WSL before any manifest is treated as working. | SR-08, SR-19, SR-20 cannot be marked DONE until they are executed in WSL. |
| A-3 | Team is 2 members, not 3–4 as the brief suggests. Each member covers two roles (§3). | Scope is held to what two people can build and demo in the remaining days; no role is left unfilled on paper. |
| A-4 | **No IBM QRadar access exists.** QRadar is documented-as-design only: SIEM rules, log formats and alert flows are written down in Phase 6, and the live demo uses Prometheus/Grafana/Falco output. No QRadar deployment, screenshot or log is claimed. | SR-14 and SR-17 are designed so the detection works without QRadar; the SIEM handoff is a written spec, not a running system. |
| A-5 | CI is GitHub Actions. | SR-13 gates run in GitHub Actions (Phase 6). |
| A-6 | AI/ML is a small evaluated prototype (scikit-learn on lab metrics/logs), not a production detector. Its evaluation numbers are reported as measured, even if they are poor. | SR-15 is scoped to what can honestly be built and measured before 25 December. |
| A-7 | Submission 25 December 2026, 11:59 PM PKT; live defence 26 December 2026 (brief §2, §6). | Phase 1 closes 23 December; Phases 2–6 run 23–25 December. |

## 8. Open items — resolved

The draft carried five open items. All five are resolved here and are not re-opened:

1. **Team members and roles** — resolved in §3: two members, four roles split between them.
2. **Topic focus** — resolved in §1: Campus Event Monitoring System (A4) plus the A3 web-based binary exploit service.
3. **QRadar** — resolved by assumption A-4: documented-as-design only, no access exists, nothing claimed.
4. **Deployment target** — resolved by assumption A-2: the student's own laptop in WSL Ubuntu.
5. **Framework mapping** — resolved in `03-framework-mapping.md` (every SR requirement mapped to NIST CSF, OWASP ASVS v5.0, MITRE ATT&CK, SABSA, ISO/IEC 27034 and CSA CCM).

## 9. Traceability

| Requirement | Threat(s) answered | Phase that closes it | Evidence (if DONE) |
| --- | --- | --- | --- |
| SR-01 | S-01, S-02, S-03, E-03 | Phase 4 (re-proven) | `reports/evidence-a4/11-security.txt` |
| SR-02 | S-03, T-02, I-03 | Phase 5 (Vault) | `reports/evidence-a4/01-redis-start.txt` |
| SR-03 | S-04, D-01 | — (done) | `reports/evidence-a4/11-security.txt` |
| SR-04 | D-01 | — (done) | `reports/evidence-a4/05-kafka-duplicate.txt` |
| SR-05 | E-01, D-02 | — (done) | `reports/evidence-a3/exploit-hardened-fail.txt` |
| SR-06 | E-01, I-01 | — (done) | `src/vuln_fixed.c`, A3 mitigations §2–4 |
| SR-07 | E-01 | — (done) | `reports/evidence-a3/checksec-hardened.txt` |
| SR-08 | E-02 | Phase 4 (execute) | DESIGNED-ONLY |
| SR-09 | S-01, S-02, S-04, E-03 | Phase 3/5 | — |
| SR-10 | T-01, I-02 | Phase 3/5 | — |
| SR-11 | S-05 | Phase 3 | — |
| SR-12 | I-03 | Phase 5 | — |
| SR-13 | T-04, T-05, E-01 | Phase 6 | — |
| SR-14 | R-02, E-01 | Phase 6 | — |
| SR-15 | R-01, R-02 | Phase 6 | — |
| SR-16 | S-05, E-01, I-04 | Phase 3 | — |
| SR-17 | R-01, R-02 | Phase 6 | — |
| SR-18 | D-01, D-03 | Phase 3 | — |
| SR-19 | T-04 | Phase 4/6 | — |
| SR-20 | S-01, S-02, E-03 | Phase 4 | — |

## 10. Sources

- Brief: `~/workspace/user/files/SSD_Lab_Final_Project_Fall_2026.doc` (§2 team, §5 requirements, §6 Phase 1, §7 rubric).
- A3: `reports/evidence-a3/`, `docs/A3-mitigations.md`, `docs/A3-integration-final-lab-notes.md`.
- A4: `reports/evidence-a4/`, `docs/A4-security-notes.md`, `docs/A4-kafka-pulsar-redis-comparison.md`.
- Companion Phase 1 documents: `02-threat-model-STRIDE.md`, `03-framework-mapping.md`, `04-risk-matrix.md`.
