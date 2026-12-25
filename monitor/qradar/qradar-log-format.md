# =====================================================================
# DOCUMENTED-AS-DESIGN — IBM QRadar log format (CYC386 SSD Lab Final, Phase 6)
#
# NO QRadar access exists in this environment. No log source was ever
# configured in a QRadar console and no event in this format was ever
# received by QRadar. The formats below are the specification for how
# events WOULD be forwarded if a console were available, and the sample
# events are dummy data written for the design document and the Dec 26
# demo script. Validated by syntax review only.
# =====================================================================
#
# QRadar log format — Campus Event Monitoring System
#
# Two formats are used, matching what each producer can emit:
# - LEEF 2.0 for the Flask greet-service and Falco (structured, with
#   named fields QRadar can parse into custom properties).
# - CEF for the broker logs (Kafka / Pulsar / Redis) forwarded via
#   rsyslog, because the brokers emit plain syslog lines.
#
# Common rules for every event: localhost-only sources, dummy data only,
# no real credentials, no real user data, UTC timestamps (ISO 8601).

## 1. LEEF 2.0 — Flask greet-service events

Format:
```
LEEF:2.0|Campus|GreetService|1.0|<eventid>|<tab>devTime=<ts><tab>src=<ip>
<tab>usrName=<user><tab>reason=<reason><tab>...
```

Events the Flask app emits (eventid / fields):

| eventid | Meaning | Extra fields |
|---|---|---|
| `greet_request` | A /greet request was served | `nameLength`, `status` |
| `greet_blocked` | WEB_CHECKS blocked the request | `reason` = too_long / bad_chars, `nameLength` |
| `greet_helper_failure` | Helper binary non-zero exit / timeout | `exitCode`, `timeout` |
| `greet_exploit_attempt` | Blocked input classified as exploit-like (over-long AND non-printable) | `reason`, `nameLength` |

Sample events (dummy data — the name "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" is a 41-char demo string, not a real user):

```
LEEF:2.0|Campus|GreetService|1.0|greet_blocked|	devTime=2026-12-26T10:00:00Z	src=127.0.0.1	usrName=demo	reason=too_long	nameLength=41	status=400
LEEF:2.0|Campus|GreetService|1.0|greet_request|	devTime=2026-12-26T10:00:05Z	src=127.0.0.1	usrName=demo	nameLength=6	status=200
LEEF:2.0|Campus|GreetService|1.0|greet_helper_failure|	devTime=2026-12-26T10:01:00Z	src=127.0.0.1	usrName=demo	exitCode=139	timeout=false
LEEF:2.0|Campus|GreetService|1.0|greet_exploit_attempt|	devTime=2026-12-26T10:02:00Z	src=127.0.0.1	usrName=demo	reason=too_long	nameLength=128	status=400
```

## 2. LEEF 2.0 — Falco alerts

Format:
```
LEEF:2.0|Campus|Falco|1.0|<eventid>|<tab>devTime=<ts><tab>severity=<priority>
<tab>rule=<rule><tab>container=<name><tab>image=<image><tab>...
```

eventid values map 1:1 to monitor/falco/falco-rules.yaml:

| eventid | Falco rule | Extra fields |
|---|---|---|
| `falco_unexpected_parent` | Campus Helper Binary Unexpected Parent | `parent`, `command` |
| `falco_flag_file_written` | Campus Flag File Written | `filename` |
| `falco_shell_in_container` | Campus Shell Spawned In Container | `shell`, `parent` |
| `falco_sensitive_file_read` | Campus Sensitive File Read | `filename` |
| `falco_outbound_connection` | Campus Greet Service Outbound Connection | `destination_ip`, `destination_port` |

Sample events (dummy data):

```
LEEF:2.0|Campus|Falco|1.0|falco_flag_file_written|	devTime=2026-12-26T10:05:00Z	severity=Critical	rule=Campus Flag File Written	container=greet-service	image=cyc386-greet-hardened	filename=/tmp/pwned.txt	username=appuser
LEEF:2.0|Campus|Falco|1.0|falco_shell_in_container|	devTime=2026-12-26T10:06:00Z	severity=Critical	rule=Campus Shell Spawned In Container	container=greet-service	image=cyc386-greet-hardened	shell=bash	parent=python3	username=appuser
LEEF:2.0|Campus|Falco|1.0|falco_outbound_connection|	devTime=2026-12-26T10:07:00Z	severity=Warning	rule=Campus Greet Service Outbound Connection	container=greet-service	image=cyc386-greet-hardened	destination_ip=93.184.216.34	destination_port=443	username=appuser
```

## 3. CEF — broker logs (Kafka / Pulsar / Redis)

Brokers emit plain syslog; rsyslog (see qradar-forwarding.md) wraps
each line in CEF before forwarding. Format:

```
CEF:0|Campus|<device>|1.0|<signature-id>|<name>|<severity>|src=<ip> msg=<original log line>
```

Sample events (dummy data):

```
CEF:0|Campus|Kafka|1.0|kafka-error|Broker Error|5|src=127.0.0.1 msg=[KafkaServer id=1] ERROR Fatal error during KafkaServer startup
CEF:0|Campus|Redis|1.0|redis-auth-failure|Redis Auth Failure|7|src=127.0.0.1 msg=WRONGPASS invalid username-password pair or user is disabled.
CEF:0|Campus|Pulsar|1.0|pulsar-error|Pulsar Error|5|src=127.0.0.1 msg=ERROR Failed to start Pulsar standalone
```

## 4. Custom properties (QRadar DSM mapping, to configure if a console is ever available)

| Property | Source field | Regex / LEEF key |
|---|---|---|
| Event Name | LEEF eventid | `\|[^|]*\|[^|]*\|[^|]*\|([^|]+)\|` |
| Source IP | `src` | `src=([0-9.]+)` |
| Username | `usrName` / `username` | `(?:usrName\|username)=(\S+)` |
| Block reason | `reason` | `reason=(\S+)` |
| Filename | `filename` | `filename=(\S+)` |
| Container | `container` | `container=(\S+)` |
| Destination IP | `destination_ip` | `destination_ip=([0-9.]+)` |
| Destination port | `destination_port` | `destination_port=([0-9]+)` |

## 5. What is NOT in this design
- No real QRadar DSM, no log-source definition exported from a console
  (there is no console to export from).
- No real credentials, tokens or API keys appear in any event.
- The Flask app does not emit LEEF today — app.py logs to stdout only.
  Emitting LEEF is a Phase 3/4 follow-up (a logging formatter), exactly
  like the /metrics endpoint noted in monitor/prometheus/prometheus.yml.
