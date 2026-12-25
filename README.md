# SSD Lab Final Project — End-to-End Secure Cloud-Native DevSecOps Platform

**Course:** CYC386 Secure Software Design & Development, Fall 2026
**Instructor:** Engr. Muhammad Ahmad Nawaz
**Weight:** 50% of Final Lab Grade (brief §12)
**Due:** Friday 25 December 2026, 11:59 PM PKT (brief §2 / §6)
**Live demo / defense:** Saturday 26 December 2026 (brief §1)
**Submission:** MS Teams + GitHub repo (brief §12)

## Team

| Member | Registration | Role (brief §2) |
| --- | --- | --- |
| Zohaib Ahmad Tariq | FA23-BCT-054 | Lead Developer (secure coding, memory safety, Docker, web-based binary exploit) + DevSecOps Engineer |
| Muhammad Naeem | FA23-BCT-027 | Security Analyst (threat modelling, API pentesting, AI/ML, red-teaming) |

Two members (brief allows 3–4). No third or fourth member joined.

## What this repo is

The Final Lab Project (brief `~/workspace/user/files/SSD_Lab_Final_Project_Fall_2026.doc`):
a containerised, event-driven microservices platform on Docker and
Kubernetes — Apache Kafka + Apache Pulsar event streaming, Redis
caching, Terraform + HashiCorp Vault infrastructure, Prometheus /
Grafana / Loki / Falco monitoring with IBM QRadar rules, AI/ML
anomaly detection, and a web-based binary exploit red-team/blue-team
component. Built 21–23 December 2026 from verified Assignments 3
and 4 work.

## What is VERIFIED (run for real, evidence on disk)

| Piece | Evidence |
| --- | --- |
| Web-based binary exploit: vulnerable C binary (CWE-121 stack overflow, CWE-134 format string), Flask wrapper, pwntools exploit, hardened rebuild | `reports/evidence-a3/` — HTTP 200 exploit success, `flag{stack_overflow_via_http}`; HTTP 400 after hardening. Run on the authors' laptop, 127.0.0.1 only. |
| JWT auth + RBAC on the Flask service (HS256, roles admin/analyst/viewer, rate-limited login) | `reports/03-auth-tests-output.txt` — 20/20 unit tests pass. |
| API pentest, real run (36 checks × 2 modes) | `reports/03-api-pentest-report.md` — 33 PASS, 0 FAIL, 3 INFO in both modes; T80 exploit succeeds by design (vuln) / HTTP 400 (hardened). |
| SAST, real runs | `reports/03-sast-report.md` — Bandit 13 findings (0 High, 1 Medium, 12 Low), Semgrep 1 finding; every finding dispositioned. |
| AI/ML anomaly prototype, real train + evaluate | `reports/03-ml-evaluation.md` — IsolationForest, synthetic data seed 42: precision 1.0000, recall 0.9667, F1 0.9831. Synthetic data only — stated in the report. |
| Campus Event Monitoring System: Kafka + Pulsar producers/consumers, Redis latest-status store | `reports/evidence-a4/` — Kafka 12 events / 3 partitions, Pulsar 10 events, Redis 10 sources / 22 events, restart + duplicate + redelivery tests passed. |
| TLS 1.3 cert generation | `docker/configs/tls/` — `gen-certs.sh` run in /tmp, CA/server/client certs created (EC P-384), `openssl verify` OK. Test certs deleted; none committed. |
| Prometheus /metrics endpoint on the Flask app | Verified live 23 Dec 2026 — `greet_requests_total`, `greet_blocked_total{reason}`, `greet_exploit_attempts_total`, `helper_failures_total`, `flask_http_request_total{method,status}`, latency histogram. |
| All YAML/JSON validated | `reports/04-validation-log.txt` (159 checks PASS), `reports/06-validation-log.txt` (ALL CHECKS PASSED). |

## What is DESIGN-ONLY (written + validated, never executed here)

This machine cannot start Docker containers, cannot run Kubernetes,
and Java cannot open TCP connections — so the following were written
and statically validated but never run here. Each file says so.
The laptop runbook (`LAPTOP-RUNBOOK.md`) gives the exact commands
for the student's WSL Ubuntu laptop.

| Item | Status |
| --- | --- |
| Docker images (greet + event-streaming) + Trivy scan | Dockerfiles written + hardening-checked; build/scan on the laptop |
| Kubernetes manifests + Helm chart + NetworkPolicies + RBAC | YAML validated (159 checks); `kubectl apply` on the laptop |
| Kyverno / OPA Gatekeeper policies | YAML validated; install + rejection test on the laptop |
| CIS benchmark compliance report | `reports/04-cis-compliance-report.md` — Docker 16 IMPLEMENTED, K8s 21 IMPLEMENTED; live-scan rows marked NOT VERIFIED |
| Terraform plan/apply | HCL written + manually checked; `terraform init/plan/apply` on the laptop (no terraform binary here) |
| Vault deployment + dynamic secrets | Configs + scripts written (dummy values); start/unseal/setup on the laptop |
| CI/CD pipeline runs (GitHub Actions) | Workflows written + YAML-validated; first green run on GitHub after push |
| Prometheus/Grafana/Loki/Falco instances | Configs + dashboards written + validated; first live run on the laptop |
| IBM QRadar | **Documented-as-design only** — rules (AQL-style), LEEF/CEF format, rsyslog forwarding written; no QRadar access exists anywhere in this project |

## Phase map (brief §6)

| Phase | Deliverable | Location |
| --- | --- | --- |
| 1 — Requirements & Threat Modelling (10%) | SRD, STRIDE threat model, framework mapping, risk matrix | `docs/01-SRD.md`, `docs/02-threat-model-STRIDE.md`, `docs/03-framework-mapping.md`, `docs/04-risk-matrix.md` |
| 2 — Secure Architecture (15%) | Architecture blueprint (SABSA, Zero Trust, C4) | `docs/05-architecture-blueprint.md` |
| 3 — Secure Implementation & Testing (20%) | Hardened code, JWT+RBAC, TLS 1.3, pentest, SAST, AI/ML | `src/`, `docker/configs/tls/`, `reports/03-*` |
| 4 — Docker & Kubernetes (15%) | Dockerfiles, manifests, Helm, policies, CIS report | `docker/`, `k8s/`, `reports/04-*` |
| 5 — IaC (10%) | Terraform + Vault | `iac/` |
| 6 — DevSecOps & Monitoring (20%) | CI/CD, Prometheus/Grafana/Loki, Falco, QRadar rules | `ci/`, `.github/workflows/`, `monitor/`, `reports/06-*` |
| 7 — Final Defense (10%) | Final report, presentation, demo runbook | `docs/07-demo-runbook.md`, `LAPTOP-RUNBOOK.md`, final report + slides (see below) |

## Layout (brief §8)

```
/docs     SRD, threat model, architecture, framework mapping, reports, demo runbook
/src      Source code (binary-exploit + event-streaming + ml)
/docker   Dockerfiles & build scripts, Compose topology, TLS configs
/k8s      Kubernetes manifests, Helm chart, Kyverno/OPA policies
/iac      Terraform + Vault
/ci       CI/CD configurations (mirrored in .github/workflows/)
/monitor  Prometheus, Grafana, Loki, Falco, QRadar setup
/reports  Test & compliance reports + A3/A4 evidence
/README.md This file
/LAPTOP-RUNBOOK.md  Exact commands for the laptop (Docker/K8s/live runs)
```

## Final submission package (25 Dec 2026)

- Final executive report: `Zohaib_Ahmad_Tariq_FA23-BCT-054_SSD_Lab_Final_Report.docx` + `.pdf`
- Presentation: `Zohaib_Ahmad_Tariq_FA23-BCT-054_SSD_Lab_Final_Presentation.pptx`
- Demo runbook: `docs/07-demo-runbook.md` (+ `LAPTOP-RUNBOOK.md`)
- Submission ZIP (short Teams-safe name, full name included) with the
  repo contents + report + slides.

## Honesty rules for this repo

- Every claim traces to the brief or to a file verified on disk.
  No invented run results, screenshots, or grades.
- `docker/` and `k8s/` items marked NOT EXECUTED / NOT VERIFIED were
  designed but never run.
- No QRadar access exists — QRadar work is documented-as-design.
- All lab runs are localhost-only, dummy data only.
- No real credentials anywhere; secrets only as `.env.example`
  placeholders or `CHANGE-ME-*` values.
