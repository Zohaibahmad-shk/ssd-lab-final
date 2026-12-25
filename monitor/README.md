# monitor/ — Phase 6, brief §6 (built 23 Dec 2026)

Status on 23 Dec 2026: BUILT, NOT RUN. Configs, dashboards, rules and
docs below exist and are validated for syntax (see
`../reports/06-validation-log.txt`). No Prometheus, Grafana, Loki,
Falco or QRadar instance exists in this environment, so nothing here
has ever executed against a live service. The first live run happens
on the laptop during the Dec 26 demo.

| Path | What it is |
|---|---|
| `prometheus/prometheus.yml` | Scrape configs: Flask /metrics (:5000), Kafka JMX exporter (:9308), Pulsar (:8080), Redis exporter (:9121), node exporter (:9100), cAdvisor (:18080), Falco (:8765) — all 127.0.0.1 |
| `prometheus/alerts.yml` | Alerts: high error rate, broker down, Redis down, exploit-attempt spike, Falco spike, disk full |
| `prometheus/recording-rules.yml` | Pre-computed series used by the Grafana dashboards |
| `grafana/platform-overview.json` | Dashboard: service health, event throughput, error rate, latency |
| `grafana/security-events.json` | Dashboard: exploit attempts, auth/blocked failures, Falco alerts |
| `loki/loki-config.yaml` | Loki, local filesystem storage, 127.0.0.1:3100 only |
| `loki/promtail-config.yaml` | Promtail: Flask log, Kafka/Pulsar/Redis container logs, Falco alerts |
| `loki/loki-queries.md` | LogQL cheat-sheet with the queries used in the demo |
| `falco/falco-rules.yaml` | 5 real Falco rules (helper-binary parent, flag file, shell in container, sensitive file read, outbound connection) |
| `qradar/qradar-rules.md` | 6 rules in AQL-style, STRIDE + MITRE mapped — DOCUMENTED-AS-DESIGN |
| `qradar/qradar-log-format.md` | LEEF/CEF event format + sample events — DOCUMENTED-AS-DESIGN |
| `qradar/qradar-forwarding.md` | rsyslog forwarding to a stand-in collector — DOCUMENTED-AS-DESIGN |

## Open items (not hidden)
- Flask `/metrics` endpoint: DONE 23 Dec 2026 — `src/binary-exploit/app.py`
  exposes /metrics itself (in-process exposition, no extra dependency;
  verified live the same day). The flask-greet scrape target works.
- The Flask app does not emit LEEF today (stdout only); emitting LEEF
  is a laptop follow-up (see `qradar/qradar-log-format.md` §5).
- QRadar: no access exists. Rules are written and mapped, log format
  specified, forwarding shown to a stand-in collector. The report must
  say so plainly. Do not claim a QRadar deployment that did not happen.
- AI/ML anomaly detection: built in Phase 3 — `src/ml/anomaly_model.py`
  (IsolationForest), evaluated for real on synthetic data (seed 42:
  precision 1.0000, recall 0.9667, F1 0.9831; see
  `../reports/03-ml-evaluation.md`). Synthetic data only — real-traffic
  evaluation is a laptop follow-up.

What already exists (reused, not a substitute):
- `../src/event-streaming/monitor.py` — reads latest status from Redis
  only. It is a monitoring VIEW, not Prometheus/Grafana/Falco/QRadar.
- A4 `reports/evidence-a4/11-security.txt` — listener and auth checks that
  the monitoring setup should reproduce continuously instead of once.
