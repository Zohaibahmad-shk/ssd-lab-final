# Risk Matrix

**Project:** End-to-End Secure Cloud-Native DevSecOps Platform — Campus Event Monitoring System (CYC386 Lab Final)
**Course:** CYC386 Secure Software Design & Development, Fall 2026
**Instructor:** Engr. Muhammad Ahmad Nawaz
**Team:** Zohaib Ahmad Tariq (FA23-BCT-054); Muhammad Naeem (FA23-BCT-027)
**Version:** 1.0 — 23 December 2026
**Status:** FINAL for Phase 1 (brief §6 Phase 1, §9 checklist "Threat Model & Risk Matrix").
**Companion documents:** `01-SRD.md` (requirements), `02-threat-model-STRIDE.md` (STRIDE analysis — the scores here are identical to §3 of that document), `03-framework-mapping.md`.

## 1. How the scores work

**Risk = Likelihood (1–5) × Impact (1–5).** Likelihood is judged for the lab as it stands today — the team's own laptop, all services bound to 127.0.0.1, dummy data only — not for a production deployment. That matters: the unauthenticated brokers (S-01/S-02/E-03) are a real gap, but in the lab the localhost bind contains them, so they score 12 instead of 20. If the deployment ever moves off localhost, those scores go up and the matrix must be re-done.

Each row also carries a DREAD-style justification: **Damage** (what breaks), **Reproducibility** (how reliably the attack repeats), **Exploitability** (how much skill/tooling it needs), **Affected users** (how much of the system it touches), **Discoverability** (how easy it is to find). The five letters are not averaged into a number — they are the reasoning behind the Likelihood and Impact scores, written out so the examiner can check them.

**Owners:** Zohaib (Lead Developer — owns the code, the build and the platform) or Naeem (Security Analyst — owns the testing, the red-team runs and the detection). The owner is the person who does the mitigation work, not just the person who wrote the row.

**Mitigation status** is one of: MITIGATED (control proven by a run, evidence named), PARTIAL (some control in place, more work due), OPEN (no control yet — the phase that addresses it is named), ACCEPTED (the risk is knowingly carried, with the reason stated). "Accepted" is used only for E-01's vulnerable build, which is kept on purpose as the red-team target for the 26 December demo.

## 2. The 5 × 5 matrix

Impact → runs across, Likelihood ↓ runs down. Each cell lists the threats that fall in it.

| Likelihood \ Impact | 1 — Negligible | 2 — Minor | 3 — Moderate | 4 — Major | 5 — Severe |
| --- | --- | --- | --- | --- | --- |
| **5 — Almost certain** | — | — | — | — | — |
| **4 — Likely** | — | — | — | — | **E-01** (20) |
| **3 — Possible** | — | — | S-05 (9), R-01 (9), R-02 (9) | S-01 (12), S-02 (12), E-03 (12), T-01 (12), I-02 (12) | — |
| **2 — Unlikely** | — | I-04 (4) | I-01 (6), S-04 (6), D-01 (6), D-03 (6), I-03 (6) | T-04 (8), T-05 (8) | E-02 (10) |
| **1 — Rare** | — | — | D-02 (3), T-02 (3) | T-03 (4), S-03 (4) | — |

Reading the matrix: nothing sits in the top row (no threat is almost certain in the lab), one threat sits in the red corner (E-01, risk 20), five sit at risk 12 (the broker/TLS group), and the long tail at risk 3–9 is mostly controls already in place or work scheduled for Phases 3–6.

## 3. Scored register

| # | Threat (STRIDE) | L | I | Risk | DREAD-style justification | Owner | Mitigation status | Phase |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| E-01 | Stack overflow → code execution via web (E) | 4 | 5 | **20** | Damage: full code execution from a web request; the exploit wrote `/tmp/pwned.txt` and printed the flag. Reproducibility: deterministic — same payload, same result, shown twice (HTTP run and re-test). Exploitability: needs a cyclic-pattern offset (72) and a fixed `win()` address — standard tooling (GDB, pwntools). Affected users: the whole greet service and anything it can reach. Discoverability: trivial — the binary is the demo target and its bugs are documented in the A3 report. | Naeem (red-team run) / Zohaib (hardened build) | ACCEPTED for the vulnerable build (kept deliberately as the red-team target for the 26 Dec demo); MITIGATED in the hardened build (SR-05/SR-06/SR-07, evidence `reports/evidence-a3/exploit-hardened-fail.txt`) | Demo (P7); fix proven in P3 |
| S-01 | Unauthenticated Kafka publish/read (S) | 3 | 4 | 12 | Damage: fake events in the stream, real events read by anyone. Reproducibility: any Kafka client, no credentials needed. Exploitability: low skill — `kafka-console-producer` against port 9092. Affected users: every consumer and the monitoring view. Discoverability: easy — PLAINTEXT on a well-known port. Likelihood is 3, not 5, only because the lab bind (127.0.0.1) keeps it off the network. | Zohaib | OPEN | P3/P5 (SR-09) |
| S-02 | Unauthenticated Pulsar admin + pub/sub (S) | 3 | 4 | 12 | Damage: same as S-01, plus admin commands (tenant/namespace control). Reproducibility: any Pulsar client. Exploitability: low skill. Affected users: the whole Pulsar side. Discoverability: easy — auth disabled is in the broker log. Likelihood 3 for the same bind reason as S-01. | Zohaib | OPEN | P3/P5 (SR-09) |
| E-03 | Unauthenticated broker admin — create/delete topics, change ACLs (E) | 3 | 4 | 12 | Damage: an attacker can delete topics or reconfigure the brokers. Reproducibility: same as S-01/S-02. Exploitability: low skill. Affected users: the whole event pipeline. Discoverability: easy. Same root cause as S-01/S-02, scored together with them. | Zohaib | OPEN | P3/P5 (SR-09); contained in the lab by SR-01/SR-20 |
| T-01 | Event payload tampering in transit (T) | 3 | 4 | 12 | Damage: a tampered event makes the monitoring view show false campus status. Reproducibility: any man-in-the-middle on the path, or any client that can publish (see S-01). Exploitability: low skill on a PLAINTEXT stream. Affected users: every consumer of that topic. Discoverability: easy — no TLS anywhere in the lab. | Zohaib | OPEN | P3/P5 (SR-10) |
| I-02 | Event stream readable on the network (I) | 3 | 4 | 12 | Damage: every event visible to anyone who can reach the brokers. Reproducibility: subscribe and read. Exploitability: low skill. Affected users: all event data. Discoverability: easy. Same root cause as T-01. | Zohaib | OPEN | P3/P5 (SR-09/SR-10) |
| E-02 | Container escape / privilege gain (E) | 2 | 5 | 10 | Damage: full host compromise if a container escapes. Reproducibility: depends on a container vulnerability — none demonstrated. Exploitability: high skill. Affected users: the whole laptop. Discoverability: moderate — the design (non-root, read-only, dropped caps) is written down but was never executed, so its real strength is unproven. Likelihood 2 because the containers have never run. | Zohaib | OPEN (design exists, never executed) | P4 (SR-08/SR-20) |
| S-05 | Impersonation at the web service (S) | 3 | 3 | 9 | Damage: anyone can call the greet service as anyone. Reproducibility: every request, no auth exists. Exploitability: none needed. Affected users: the greet service only — it does almost nothing privileged today, which caps the impact at 3. Discoverability: trivial. | Zohaib | OPEN | P3 (SR-11) |
| R-01 | No broker audit trail (R) | 3 | 3 | 9 | Damage: an attacker probing the brokers leaves no record, so the team cannot prove what happened. Reproducibility: every unauthenticated action is invisible. Exploitability: n/a — this is the absence of a control. Affected users: the whole event pipeline. Discoverability: trivially known to the team (A4 security-notes §4.2). | Naeem | OPEN | P6 (SR-17) |
| R-02 | No audit trail of exploit attempts (R) | 3 | 3 | 9 | Damage: exploit attempts against the web service are only in a raw Flask log with no alerting. Reproducibility: every attempt. Exploitability: n/a. Affected users: the greet service. Discoverability: known (A3 `flask-vuln.log` exists but nothing watches it). | Naeem | OPEN | P6 (SR-14/SR-17) |
| T-04 | Container image tampering (T) | 2 | 4 | 8 | Damage: a tampered image deploys a backdoored service. Reproducibility: needs access to the build or the registry. Exploitability: moderate skill. Affected users: every service deployed from that image. Discoverability: moderate — no signing or scanning exists to notice. Likelihood 2 while images are built by hand on one laptop. | Zohaib | OPEN | P4/P6 (SR-19) |
| T-05 | IaC / pipeline tampering (T) | 2 | 4 | 8 | Damage: a backdoored service deployed through a compromised pipeline. Reproducibility: needs pipeline access. Exploitability: moderate skill. Affected users: the whole platform. Discoverability: moderate. Likelihood 2 because no IaC or pipeline exists yet — the risk appears when Phases 5–6 build it, and the controls (SR-13/SR-19) have to be built in from the start, not bolted on. | Zohaib | OPEN | P5/P6 (SR-13/SR-19) |
| I-01 | Format-string stack leak (I) | 2 | 3 | 6 | Damage: stack addresses leak through the web response, helping aim a later exploit. Reproducibility: deterministic in the vulnerable build. Exploitability: low skill (`%x %x`). Affected users: the greet service. Discoverability: easy — it is a documented A3 bug (CWE-134). Likelihood 2 because the hardened build prints the format string literally (evidence `reports/evidence-a3/nonroot-run.txt`); the residual risk is a regression or a second format-string site. | Zohaib | MITIGATED in the hardened build (SR-06); residual risk carried | P3 (SR-13 Semgrep rule prevents recurrence) |
| S-04 | Fake events from a spoofed producer (S) | 2 | 3 | 6 | Damage: a well-formed fake event gets stored and shown. Reproducibility: any client that can reach the brokers. Exploitability: low skill — the event format is in the repo. Affected users: the monitoring view. Discoverability: easy. Likelihood 2 because consumer validation (SR-03) blocks malformed fakes; only a well-formed fake gets through, and only until producer auth (SR-09) lands. | Naeem | PARTIAL | P3/P5 (SR-09) |
| D-01 | Oversized events exhaust memory (D) | 2 | 3 | 6 | Damage: consumer or Redis memory exhaustion. Reproducibility: send large payloads repeatedly. Exploitability: low skill. Affected users: the pipeline. Discoverability: easy — the 4 KB limit is in the code. Likelihood 2 because the 4 KB limit (SR-03) holds; what is untested is repeated valid-size events, which is why SR-18 adds rate limiting. | Zohaib | PARTIAL | P3 (SR-18) |
| D-03 | Broker / Redis DoS (D) | 2 | 3 | 6 | Damage: single-node brokers with no replication stop, and the event history is only as safe as the local disk. Reproducibility: untested — A4 did no DoS testing (the assignment forbade it). Exploitability: unknown. Affected users: the whole pipeline. Discoverability: known limitation (A4 security-notes §3). Likelihood 2 is an estimate, not a measurement; Phase 3 runs a controlled localhost-only availability test (SR-18) to replace it with a measured number. | Naeem | OPEN | P3 (SR-18) |
| I-03 | Secrets in plain files (I) | 2 | 3 | 6 | Damage: a leaked Redis password gives full read/write on the status store. Reproducibility: one accidental commit. Exploitability: none — the file is the secret. Affected users: Redis and anything behind it. Discoverability: easy if the file is ever submitted. Likelihood 2 because the password lives only in `lab/.env` (mode 600, never submitted) and a grep verified no real password in the submitted files (evidence `reports/evidence-a4/11-security.txt`). Vault (SR-12) removes the failure mode in Phase 5. | Zohaib | PARTIAL | P5 (SR-12) |
| I-04 | Verbose errors leak host info (I) | 2 | 2 | 4 | Damage: error pages or messages reveal paths, versions or internal limits. Reproducibility: trigger an error and read the response. Exploitability: none. Affected users: the web service. Discoverability: assessed in Phase 1 (`02-threat-model-STRIDE.md` §2, I-04) — no stack trace or host detail was observed in any A3 evidence run; the hardened re-test returns a plain 400. Likelihood 2 and impact 2 because the exposure is Flask defaults and a future debug setting, not a demonstrated leak. | Naeem | PARTIAL | P3 (SR-16 pentest verifies) |
| T-03 | Flag file / binary output overwritten (T) | 1 | 4 | 4 | Damage: the exploit wrote `/tmp/pwned.txt` — proof of arbitrary file write from a web request. Reproducibility: deterministic in the vulnerable build. Exploitability: same as E-01. Affected users: the greet service host. Discoverability: demonstrated. Likelihood 1 because the hardened build + web checks stop the exploit before the binary runs (evidence `reports/evidence-a3/exploit-hardened-fail.txt`); the residual risk needs the vulnerable build to be reachable, which it is only during the demo. | Naeem | MITIGATED in the hardened build; ACCEPTED for the vulnerable build during the demo | Demo (P7) |
| S-03 | Unauthenticated Redis access (S) | 1 | 4 | 4 | Damage: full read/write on every key. Reproducibility: `redis-cli` with no password. Exploitability: none. Affected users: the whole status store. Discoverability: trivial — Redis has no password by default. Likelihood 1 because `--requirepass` + `protected-mode yes` are set and tested (NOAUTH/WRONGPASS/PONG, evidence `reports/evidence-a4/01-redis-start.txt`); the residual risk is a misconfigured restart. | Zohaib | MITIGATED (lab); residual risk carried to Vault in P5 | P5 (SR-12) |
| D-02 | Oversized input crashes the helper (D) | 1 | 3 | 3 | Damage: the helper process dies. Reproducibility: send a >63-char name. Exploitability: none. Affected users: one request. Discoverability: trivial. Likelihood 1 because three layers hold — the 32-char web limit, the 63-char binary limit, and the stack canary (A3 mitigations §1–5). | Zohaib | MITIGATED | — |
| T-02 | Fake status written directly to Redis (T) | 1 | 3 | 3 | Damage: the monitoring view shows false status, bypassing event validation. Reproducibility: `redis-cli SET` with the password. Exploitability: needs the password (see S-03). Affected users: the monitoring view. Discoverability: easy if Redis auth fails. Likelihood 1 — same mitigation as S-03. | Zohaib | MITIGATED (lab) | P5 (SR-12) |

## 4. Risk treatment summary

| Treatment | Threats | Count |
| --- | --- | --- |
| MITIGATED (proven by a run) | E-01 (hardened build), I-01, T-03 (hardened build), S-03, D-02, T-02 | 6 |
| PARTIAL (some control, more due) | S-04, D-01, I-03, I-04 | 4 |
| OPEN (no control yet) | S-01, S-02, E-03, T-01, I-02, E-02, S-05, R-01, R-02, T-04, T-05, D-03 | 12 |
| ACCEPTED (deliberate, for the demo) | E-01 (vulnerable build), T-03 (vulnerable build) | 2 (same builds as above) |

The OPEN set is the Phase 3–6 build plan, in priority order: broker authentication and TLS first (S-01/S-02/E-03/T-01/I-02, Phases 3/5), then container hardening executed for real (E-02, Phase 4), then web-service auth (S-05, Phase 3), then audit logging and runtime detection (R-01/R-02, Phase 6), then image provenance and pipeline controls (T-04/T-05, Phases 4–6), and the controlled availability test (D-03, Phase 3).

## 5. What changes these scores

- **If anything binds to a real network address** (not 127.0.0.1), S-01/S-02/E-03/T-01/I-02 jump to likelihood 4–5 and the matrix must be re-scored before that deployment runs.
- **When Phase 4 executes the containers**, E-02 must be re-scored on what actually runs, not on the design.
- **When the Phase 3 availability test runs**, D-03 gets a measured score instead of the estimate above.
- **After the 26 December demo**, the vulnerable build is retired; E-01 and T-03 drop to the hardened-build residual (risk 4 and below) and the ACCEPTED entries close.

## 6. Sources

- Brief: `~/workspace/user/files/SSD_Lab_Final_Project_Fall_2026.doc` (§6 Phase 1, §9 checklist).
- Threats and evidence: `02-threat-model-STRIDE.md` §2; requirements: `01-SRD.md` §5; framework mapping: `03-framework-mapping.md`.
- A3 evidence: `reports/evidence-a3/` (exploit runs, checksec, non-root run, pwned.txt). A4 evidence: `reports/evidence-a4/` (Redis auth, security checks, duplicate/restart/redelivery tests).
