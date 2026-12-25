# =====================================================================
# DOCUMENTED-AS-DESIGN — IBM QRadar rules (CYC386 SSD Lab Final, Phase 6)
#
# NO QRadar access exists in this environment. There is no QRadar
# console, no QRadar log source, and no deployment. These rules were
# written and mapped to STRIDE threats and MITRE ATT&CK IDs, and
# validated by syntax review only — NOT by a live console test.
# Do not claim a QRadar deployment, a tested rule, or a QRadar alert
# from this project. The live detection path on the laptop is
# Falco + Prometheus alerts + Loki queries; QRadar is the design for
# how those same events would be correlated if a console were available.
# =====================================================================
#
# QRadar rules — Campus Event Monitoring System
# Log sources assumed (see qradar-log-format.md): Flask greet-service
# (LEEF), Kafka/Pulsar/Redis broker logs (syslog), Falco alerts (LEEF).
# Offense naming: "Campus <what happened> — <source>".

## Rule 1 — Campus Exploit Attempt Burst
- Purpose: many blocked /greet inputs in a short window = active probing
  of the A3 attack surface (over-long name, bad characters).
- STRIDE: Tampering. MITRE ATT&CK: T1203 Exploitation for Client
  Execution (web-reachable native helper), T1595.002 Active Scanning:
  Vulnerability Scanning.
- AQL (test against the Flask log source):
```sql
SELECT QIDNAME(qid) AS 'Event Name', sourceip, COUNT(*) AS 'Attempts',
       MIN(starttime) AS 'First Seen', MAX(starttime) AS 'Last Seen'
FROM events
WHERE LOGSOURCETYPENAME(devicetype) = 'LEEF'
  AND eventname = 'greet_blocked'
  AND "reason" IN ('too_long', 'bad_chars')
GROUP BY sourceip
HAVING COUNT(*) > 10
LAST 5 MINUTES
```
- Test: send 12 over-long /greet?name= requests from one IP; expect one
  offense. Fewer than 10 in 5 minutes must NOT fire.
- Response: create offense (severity 7, credibility 8), notify the SOC
  mailbox, add source IP to the watchlist `Campus Suspicious Sources`.
- Related: Prometheus alert `ExploitAttemptSpike`, Falco rule
  "Campus Helper Binary Unexpected Parent".

## Rule 2 — Campus Flag File Written (Exploit Success)
- Purpose: the A3 exploit succeeded — /tmp/pwned.txt (or a flag file)
  was written. This is the highest-severity rule in the set.
- STRIDE: Tampering, Elevation of Privilege. MITRE ATT&CK: T1059
  Command and Scripting Interpreter, T1548 Abuse Elevation Control
  Mechanism, T1005 Data from Local System.
- AQL:
```sql
SELECT QIDNAME(qid) AS 'Event Name', username, sourceip, "filename",
       "container", "image"
FROM events
WHERE LOGSOURCETYPENAME(devicetype) = 'LEEF'
  AND eventname = 'falco_flag_file_written'
LAST 5 MINUTES
```
- Test: write /tmp/pwned.txt inside the greet container (demo step);
  expect an offense within one minute. Any single match must fire.
- Response: create offense (severity 10, credibility 10), page the
  on-call analyst, isolate the container (runbook: `docker stop`
  greet-service, snapshot logs, preserve /tmp/pwned.txt as evidence).
- Related: Falco rule "Campus Flag File Written" (CRITICAL).

## Rule 3 — Campus Shell Spawned in Web Container
- Purpose: a shell appeared inside the web-facing container — the
  post-exploitation step of the A3 stack-overflow attack.
- STRIDE: Elevation of Privilege. MITRE ATT&CK: T1059.004 Unix Shell,
  T1610 Deploy Container, T1059 Command and Scripting Interpreter.
- AQL:
```sql
SELECT QIDNAME(qid) AS 'Event Name', username, "shell", "parent",
       "container", sourceip
FROM events
WHERE LOGSOURCETYPENAME(devicetype) = 'LEEF'
  AND eventname = 'falco_shell_in_container'
LAST 5 MINUTES
```
- Test: run `docker exec greet-service /bin/sh` (demo step); expect an
  offense. A shell in a non-web container (kafka/pulsar/redis) must NOT
  fire this rule.
- Response: create offense (severity 9, credibility 9), notify SOC,
  quarantine the container.
- Related: Falco rule "Campus Shell Spawned In Container" (CRITICAL).

## Rule 4 — Campus Sensitive File Access
- Purpose: a container read /etc/shadow, /etc/passwd or an .env file —
  credential access from a service that never needs those files.
- STRIDE: Information Disclosure. MITRE ATT&CK: T1003 OS Credential
  Dumping, T1552.001 Unsecured Credentials: Credentials in Files,
  T1083 File and Directory Discovery.
- AQL:
```sql
SELECT QIDNAME(qid) AS 'Event Name', username, "filename", "container",
       sourceip
FROM events
WHERE LOGSOURCETYPENAME(devicetype) = 'LEEF'
  AND eventname = 'falco_sensitive_file_read'
LAST 5 MINUTES
```
- Test: `cat /etc/shadow` inside any container; expect an offense.
- Response: create offense (severity 8, credibility 8), notify SOC,
  rotate any credential that could have been in the file read.
- Related: Falco rule "Campus Sensitive File Read" (ERROR).

## Rule 5 — Campus Broker Down / Event Flow Stopped
- Purpose: Kafka, Pulsar or Redis stopped sending events — loss of the
  monitoring pipeline itself (availability + detection blindness).
- STRIDE: Denial of Service. MITRE ATT&CK: T1499 Endpoint Denial of
  Service (availability impact on the event pipeline).
- AQL (heartbeat: no events from a broker log source in 5 minutes):
```sql
SELECT LOGSOURCENAME(logsourceid) AS 'Log Source',
       MAX(starttime) AS 'Last Event'
FROM events
WHERE LOGSOURCENAME(logsourceid) IN ('campus-kafka', 'campus-pulsar',
                                      'campus-redis')
GROUP BY LOGSOURCENAME(logsourceid)
HAVING MAX(starttime) < NOW - 300000
LAST 10 MINUTES
```
- Test: stop the Redis container; expect an offense after 5 minutes of
  silence. A 1-minute gap must NOT fire (avoids restart noise).
- Response: create offense (severity 5, credibility 7), notify the
  platform owner; check the Prometheus alerts `KafkaBrokerDown` /
  `RedisDown` / `PulsarBrokerDown` for the same event.
- Related: Prometheus alert group `event-streaming`.

## Rule 6 — Campus Outbound Connection from Web Container
- Purpose: the greet-service container connected to a non-localhost
  address — exfiltration or C2 from the web tier.
- STRIDE: Information Disclosure. MITRE ATT&CK: T1041 Exfiltration
  Over C2 Channel, T1071 Application Layer Protocol, T1105 Ingress
  Tool Transfer.
- AQL:
```sql
SELECT QIDNAME(qid) AS 'Event Name', username, "destination_ip",
       "destination_port", "container"
FROM events
WHERE LOGSOURCETYPENAME(devicetype) = 'LEEF'
  AND eventname = 'falco_outbound_connection'
  AND "destination_ip" NOT IN ('127.0.0.1', '10.0.0.0/8',
                               '172.16.0.0/12', '192.168.0.0/16')
LAST 5 MINUTES
```
- Test: `curl` an external address from inside the greet container;
  expect an offense. Localhost connections must NOT fire.
- Response: create offense (severity 8, credibility 8), notify SOC,
  block the destination at the host firewall pending review.
- Related: Falco rule "Campus Greet Service Outbound Connection".

## Rule summary table
| # | Rule | STRIDE | MITRE ATT&CK | Severity |
|---|---|---|---|---|
| 1 | Exploit Attempt Burst | Tampering | T1203, T1595.002 | 7 |
| 2 | Flag File Written | Tampering, Elevation of Privilege | T1059, T1548, T1005 | 10 |
| 3 | Shell Spawned in Web Container | Elevation of Privilege | T1059.004, T1610 | 9 |
| 4 | Sensitive File Access | Information Disclosure | T1003, T1552.001, T1083 | 8 |
| 5 | Broker Down / Event Flow Stopped | Denial of Service | T1499 | 5 |
| 6 | Outbound Connection from Web Container | Information Disclosure | T1041, T1071, T1105 | 8 |
