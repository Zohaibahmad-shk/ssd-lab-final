# Demo Runbook — Saturday 26 December 2026 (live demo + defense)

**Course:** CYC386 Secure Software Design & Development, Fall 2026
**Project:** End-to-End Secure Cloud-Native DevSecOps Platform
**Team:** Zohaib Ahmad Tariq (FA23-BCT-054, Lead Developer) +
Muhammad Naeem (FA23-BCT-027, Security Analyst)
**Demo machine:** student's own laptop, WSL Ubuntu, localhost only.

Rehearse the full run-through on the demo machine the evening of
25 December, after submission. Every item below must be checked on
that machine, not assumed from another machine.

## Before the demo (evening of 25 Dec — rehearsal)

- [ ] Minikube running, all pods in `ssd-lab` Running
      (`kubectl -n ssd-lab get pods` — save the output).
- [ ] Kafka + Pulsar + Redis reachable; events seeded (12 Kafka, 10 Pulsar);
      `python3 src/event-streaming/monitor.py` shows 10 sources / 22 events.
- [ ] Greet service responding on 127.0.0.1:5000 (both binaries built).
- [ ] Red-team path ready: vulnerable binary behind Flask on 127.0.0.1
      only; exploit script ready; GDB offset (72) confirmed on this machine.
- [ ] Blue-team path ready: hardened binary + WEB_CHECKS on; exploit
      returns HTTP 400; Falco rule firing; Grafana security dashboard
      showing the attempt.
- [ ] Prometheus (9090) + Grafana (3000) + Loki (3100) up; both dashboards
      imported; Falco running.
- [ ] Fallbacks saved locally: screenshots + terminal logs of every key
      result (see LAPTOP-RUNBOOK.md §9), presentation and demo video
      playable offline.
- [ ] Laptop charged, charger packed, phone hotspot as backup network.

## Demo script (narrate each step BEFORE running it)

### 1. The system (2 min)
Show the architecture: C4 container diagram (report §2 / docs/05),
the event flow (sensors → Kafka/Pulsar → consumers → Redis → monitor),
and the trust boundaries. One sentence per component; point at the
live pods (`kubectl -n ssd-lab get pods`).

### 2. Red team — the exploit, live (5 min)
```bash
# Terminal 1 — vulnerable service
VULN_BIN=./vuln DISABLE_ASLR=1 python3 src/binary-exploit/app.py
# Terminal 2 — attack it over HTTP
python3 src/binary-exploit/exploit.py --url http://127.0.0.1:5000/greet --mode http
cat /tmp/pwned.txt        # flag{stack_overflow_via_http}
```
Say what happened: stack buffer overflow (CWE-121), offset 72,
`win()` at 0x4011a6, reached through a web request. Show the HTTP 200
and the flag file. Then show the format-string variant printing
`%x %x` literally in the hardened build (CWE-134, same root cause
class, different sink).

### 3. Blue team — the fix, live (5 min)
```bash
# Terminal 1 — hardened service
VULN_BIN=./vuln_fixed WEB_CHECKS=1 python3 src/binary-exploit/app.py
# Terminal 2 — same attack, same payload
python3 src/binary-exploit/exploit.py --url http://127.0.0.1:5000/greet --mode http
# ^ expect HTTP 400
curl -s http://127.0.0.1:5000/metrics | grep -E "greet_blocked_total|greet_exploit"
```
Explain the four layers: compiler hardening (canary, PIE, Full RELRO,
FORTIFY, NX — show `./check.sh` output), safe C (`vuln_fixed.c`, no
`strcpy`/`sprintf`/`gets`), web-layer checks (32-char limit +
allow-list → HTTP 400), and JWT auth + RBAC on the admin surface
(show a `/admin` call without a token → 401, then with an analyst
token → 403, then admin → 200).

### 4. Event pipeline, live (4 min)
```bash
python3 src/event-streaming/kafka_producer.py     # 12 events
python3 src/event-streaming/kafka_consumer.py     # lag 0 after restart
python3 src/event-streaming/pulsar_producer.py    # 10 events
python3 src/event-streaming/pulsar_consumer.py
python3 src/event-streaming/monitor.py            # 10 sources / 22 events
```
Show the duplicate test (`--repeat EVT-001` → skipped by SETNX) and
the Pulsar redelivery test. Then show the Grafana platform-overview
dashboard (throughput, error rate, Redis) and the security-events
dashboard (blocked requests, Falco alerts).

### 5. Infrastructure + pipeline (4 min — screens, not a live apply)
- Terraform: `terraform plan` output (already captured) — namespace,
  StatefulSets, NetworkPolicies; Vault dynamic secrets flow
  (app → Vault → Kafka SCRAM / Pulsar JWT / Redis password).
- Kyverno: show the denied `kubectl run bad --image=nginx:latest`
  rejection output.
- CI: GitHub Actions run — show the green run with the gates
  (Bandit, Semgrep, CodeQL, Trivy, ZAP). State plainly the first
  green run happened on GitHub after push.
- AI/ML: the evaluated prototype — seed 42 precision 1.0000,
  recall 0.9667, F1 0.9831 on synthetic data (state the synthetic-data
  limit in the same breath).
- QRadar: documented-as-design — show the AQL-style rules and the
  LEEF/CEF format; say plainly no QRadar console was available.

### 6. Close (1 min)
One slide: what is proven (list the verified runs), what is
design-only (Docker/K8s live run, Terraform apply, Vault, QRadar),
and what runs next on the laptop. Take questions.

## If something fails live

Say so plainly, show the saved evidence (screenshots / terminal logs
from the rehearsal), and move on. Do not improvise a result.

## Demo video script (record 25 Dec evening, 5–8 min, screen capture)

Same order as the live demo, condensed: (1) architecture + pods,
(2) vulnerable exploit → flag, (3) hardened → HTTP 400 + metrics,
(4) event pipeline + Grafana dashboards, (5) Terraform/Vault/CI/QRadar
screens, (6) honest close. Record at 1080p, narration over the
screen capture, no background music. Save as
`Zohaib_Ahmad_Tariq_FA23-BCT-054_SSD_Lab_Final_Demo.mp4` next to the
report. If recording is not possible in time, submit the runbook +
rehearsal screenshots instead and say so in the submission note —
do not fake a video.

## After the demo

- [ ] Stop the cluster/services (`minikube stop`, `docker compose down`).
- [ ] Confirm nothing is left exposed (no port listening on a public
      interface — `ss -tlnp` shows 127.0.0.1 only).
- [ ] Confirm the submission (MS Teams + GitHub) went through on
      25 December; keep the ZIP and the repo link.
