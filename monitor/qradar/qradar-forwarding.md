# =====================================================================
# DOCUMENTED-AS-DESIGN — IBM QRadar log forwarding (CYC386 SSD Lab Final, Phase 6)
#
# NO QRadar access exists in this environment. There is no QRadar
# console, no QRadar Event Collector, and no forwarding destination was
# ever configured or tested against QRadar. The rsyslog config below
# forwards to a STAND-IN collector on the laptop (a local syslog
# listener on 127.0.0.1:514) so the forwarding path can be exercised
# end to end without a console. The QRadar console itself was not
# available, so the rules in qradar-rules.md are validated by syntax
# review only, not by a live console test.
# =====================================================================
#
# QRadar forwarding — Campus Event Monitoring System
#
# Log flow (design):
#
#   Flask app (stdout) ──> /var/log/campus/flask.log ──┐
#   Falco alerts ────────> /var/log/falco.log ──────────┤
#   Kafka/Pulsar/Redis ──> docker logs (json-file) ─────┤
#                                                        v
#                                              rsyslog (laptop)
#                                              /etc/rsyslog.d/50-campus-qradar.conf
#                                                        |
#                                    +-------------------+-------------------+
#                                    |                                       |
#                         stand-in collector                    (if a console
#                         127.0.0.1:514 (UDP)                  ever exists)
#                         /var/log/campus/                      QRadar Event
#                         forwarded.log                         Collector
#                                                               514/UDP or
#                                                               6514/TCP TLS
#
# The stand-in collector proves the format and the flow; it is NOT
# QRadar. Nothing in this project claims an event reached QRadar.

## 1. Stand-in collector (laptop, for testing the flow)

A one-line netcat listener that writes whatever arrives to a file:

```bash
# Terminal 1 — start the stand-in collector (localhost only)
sudo nc -u -l -p 514 > /var/log/campus/forwarded.log
```

## 2. Exact rsyslog config for the laptop

File: /etc/rsyslog.d/50-campus-qradar.conf
(Template lines use the LEEF/CEF formats in qradar-log-format.md.
Replace 127.0.0.1:514 with the real QRadar Event Collector address
only if a console is ever provided — never put a real collector
address in this repo.)

```conf
# 50-campus-qradar.conf — Campus Event Monitoring -> QRadar (design)
# Forwards Flask, Falco and broker logs to the stand-in collector on
# 127.0.0.1:514 (UDP). Swap the target for a real QRadar Event
# Collector when one exists; the templates do not change.

module(load="imfile" mode="inotify")

# --- Flask greet-service log (LEEF lines written by the app's logger) ---
input(type="imfile"
      File="/var/log/campus/flask.log"
      Tag="campus-flask"
      Severity="info"
      Facility="local0")

# --- Falco alerts (one JSON alert per line; forwarded as-is) ---
input(type="imfile"
      File="/var/log/falco.log"
      Tag="campus-falco"
      Severity="warning"
      Facility="local0")

# --- Broker container logs via journald/syslog (docker --log-driver=syslog) ---
# Containers must be started with --log-driver=syslog
# --log-opt syslog-address=udp://127.0.0.1:514 --log-opt tag="campus-{{.Name}}"
# so their lines arrive here tagged campus-kafka / campus-pulsar / campus-redis.

# Forward everything tagged campus-* to the stand-in collector.
# @@ = TCP, @ = UDP. The lab uses UDP to the localhost stand-in.
if $syslogtag startswith 'campus-' then {
    action(type="omfwd"
           target="127.0.0.1"
           port="514"
           protocol="udp"
           template="RSYSLOG_SyslogProtocol23Format")
    stop
}
```

Apply it:

```bash
sudo cp 50-campus-qradar.conf /etc/rsyslog.d/
sudo systemctl restart rsyslog
sudo rsyslogd -N1   # config check — must print no errors
```

Verify the flow (stand-in only):

```bash
echo "test event from flask" >> /var/log/campus/flask.log
# The line must appear in /var/log/campus/forwarded.log within seconds.
```

## 3. What changes when a real QRadar console exists

1. Create three log sources in the QRadar console (Admin > Log Sources):
   `campus-flask` (LEEF), `campus-falco` (LEEF), `campus-brokers` (CEF),
   all protocol Syslog, port 514/UDP (or 6514/TCP with TLS).
2. Point the `omfwd` action at the Event Collector IP instead of
   127.0.0.1, switch `protocol="tcp"` and add TLS (see QRadar docs for
   the certificate step — no certificate exists in this repo).
3. Import the custom properties from qradar-log-format.md §4 and the
   rules from qradar-rules.md; run each rule's Test query in the console
   (the "Test" steps in qradar-rules.md are written for that).
4. Re-run the demo: over-long /greet request, /tmp/pwned.txt write,
   shell in the greet container — each must produce an offense.
5. Until step 4 is done on a real console, every QRadar claim in this
   project remains "documented-as-design", not "tested".

## 4. What is NOT claimed
- No event has ever been forwarded to QRadar from this project.
- No QRadar offense, rule test, or console screenshot exists.
- The stand-in collector (netcat on 127.0.0.1:514) is a local file
  writer, not a SIEM.
