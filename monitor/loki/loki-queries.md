# LogQL query cheat-sheet — Campus Event Monitoring System (Phase 6)
#
# Run against Loki on http://127.0.0.1:3100 (Grafana Explore, or
# `logcli query '<query>'`). All queries use the labels set in
# monitor/loki/promtail-config.yaml. These are the queries used in the
# Dec 26 demo; none of them has been run yet (no Loki instance exists
# in this environment).

## 1. Flask greet-service — everything
{job="flask"}

## 2. Blocked requests (WEB_CHECKS: too long / bad characters)
##    Demo step: send /greet?name=<40-char string>, then show this.
{job="flask"} |= "too long" or "Invalid characters"

## 3. Exploit-like greet requests (long / non-printable input)
{job="flask"} |~ "name=.{33,}|%[0-9a-fA-F]{2}"

## 4. Helper binary failures (non-zero exit / timeout)
{job="flask"} |= "helper binary exited" or "timed out"

## 5. Falco alerts — all, then by priority
{job="falco"}
{job="falco"} |= "Critical"
{job="falco", priority="Warning"}
{job="falco"} | json | rule="Campus Shell Spawned In Container"

## 6. Falco alert rate (metric query — matches the FalcoAlertSpike alert)
sum(rate({job="falco"}[5m]))

## 7. Kafka broker errors
{job="kafka"} |= "ERROR" or "WARN"

## 8. Pulsar errors
{job="pulsar"} |= "ERROR" or "WARN"

## 9. Redis — auth failures and errors (A4 evidence 11-security.txt, live)
{job="redis"} |= "WRONGPASS" or "NOAUTH" or "ERR"

## 10. All errors across every service in the last hour
{job=~"flask|kafka|pulsar|redis|falco"} |= "ERROR" or "Error" or "Critical"

## 11. Count of blocked greet requests in the last 5 minutes (metric query)
sum(count_over_time({job="flask"} |= "too long" or "Invalid characters" [5m]))

## Notes
# - The Flask app (src/binary-exploit/app.py) logs to stdout only. For
#   the `flask` job to see anything, run the app so its stdout lands in
#   /var/log/campus/flask.log, e.g.:
#     WEB_CHECKS=1 python3 app.py >> /var/log/campus/flask.log 2>&1
#   (create /var/log/campus/ first). Docker runs use `docker logs` /
#   the container-log jobs instead.
# - Falco writes one JSON alert per line to /var/log/falco.log; the
#   promtail pipeline extracts `priority` and `rule` as labels, so
#   query 5 can filter on them.
