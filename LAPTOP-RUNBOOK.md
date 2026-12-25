# LAPTOP-RUNBOOK.md — CYC386 SSD Lab Final (run on the student's WSL Ubuntu laptop)

**Do NOT run these steps on the build machine** — it has no Docker, no
Kubernetes, and no Java TCP. Everything below runs on the student's own
laptop in WSL Ubuntu (the route proven for CSC418), localhost-only,
dummy data only.

**Before you start:** `git clone` this repo (or `git pull` if already
cloned), then `cd ssd-lab-final`. All commands assume that directory
unless stated. Save every command output to `reports/evidence-phase7/`
as you go — the demo fallbacks depend on it.

## 0. Prerequisites

```bash
# System packages
sudo apt update && sudo apt install -y docker.io kubectl helm terraform \
  vault python3-venv python3-pip gcc gdb openssl curl jq

# Check versions (record them in reports/evidence-phase7/00-versions.txt)
docker --version; kubectl version --client; helm version
terraform version; vault version; python3 --version

# Python venv for the Flask service + ML prototype
python3 -m venv .venv && source .venv/bin/activate
pip install -r src/binary-exploit/requirements-phase3.txt
pip install -r src/ml/requirements.txt
pip install kafka-python==2.0.2 pulsar-client==3.5.0 redis==5.2.1
```

## 1. Flask greet service — vulnerable vs hardened (red-team / blue-team)

```bash
cd src/binary-exploit
./build_vuln.sh && ./build_hardened.sh
./check.sh                       # checksec on both binaries — save output
# Terminal 1 — vulnerable service (red team target)
VULN_BIN=./vuln DISABLE_ASLR=1 python3 app.py
# Terminal 2 — exploit it (expect HTTP 200 + flag)
python3 exploit.py --url http://127.0.0.1:5000/greet --mode http
cat /tmp/pwned.txt               # expect flag{stack_overflow_via_http}
curl -s http://127.0.0.1:5000/metrics   # counters incl. greet_requests_total
# Terminal 1 — stop, restart hardened (blue team fix)
VULN_BIN=./vuln_fixed WEB_CHECKS=1 python3 app.py
python3 exploit.py --url http://127.0.0.1:5000/greet --mode http
# ^ expect HTTP 400; /metrics shows greet_blocked_total{reason} rising
python3 -m unittest test_auth -v  # expect 20/20 OK
```

## 2. Docker images + Trivy scan

```bash
cd ~/ssd-lab-final   # repo root
docker build -f docker/greet-service/Dockerfile -t campus-greet-service:1.0 .
docker build -f docker/event-streaming/Dockerfile -t campus-event-streaming:1.0 .
docker run --rm -v /var/run/docker.sock:/var/run/docker.sock \
  aquasec/trivy:latest image --severity CRITICAL,HIGH campus-greet-service:1.0 \
  | tee reports/evidence-phase7/trivy-greet.txt
docker run --rm -v /var/run/docker.sock:/var/run/docker.sock \
  aquasec/trivy:latest image --severity CRITICAL,HIGH campus-event-streaming:1.0 \
  | tee reports/evidence-phase7/trivy-streaming.txt
# Expected: no CRITICAL/HIGH (if any appear, record them honestly — do not hide them)
docker compose -f docker/docker-compose.yml -f docker/docker-compose.override.yml up -d
docker compose ps   # all services healthy before continuing
```

## 3. Event streaming live run (Kafka + Pulsar + Redis)

```bash
# Option A — in Docker (compose already up from step 2):
KAFKA_BOOTSTRAP=kafka:9092 PULSAR_SERVICE_URL=pulsar://pulsar:6650 \
  REDIS_HOST=redis REDIS_PASSWORD='<redacted>' \
  python3 src/event-streaming/kafka_producer.py
python3 src/event-streaming/kafka_consumer.py   # expect 12 events, lag 0
python3 src/event-streaming/pulsar_producer.py  # expect 10 events
python3 src/event-streaming/pulsar_consumer.py
python3 src/event-streaming/monitor.py          # expect 10 sources / 22 events
# Option B — local binaries (the A4 route): see docker/scripts/start-*.sh
# and reports/evidence-a4/ for the exact commands already proven.
```

## 4. Minikube + Kubernetes + Helm + policies

```bash
minikube start --driver=docker --cni=cilium --cpus=4 --memory=8192
minikube image load campus-greet-service:1.0
minikube image load campus-event-streaming:1.0
# Plain manifests (in order):
kubectl apply -f k8s/namespace.yaml
kubectl create secret generic redis-auth --from-literal=password='<redacted>' -n ssd-lab
kubectl apply -f k8s/configmaps.yaml
kubectl apply -f k8s/serviceaccounts.yaml k8s/rbac.yaml
kubectl apply -f k8s/kafka-statefulset.yaml k8s/pulsar-statefulset.yaml k8s/redis-statefulset.yaml
kubectl apply -f k8s/greet-service.yaml
kubectl apply -f k8s/networkpolicies.yaml k8s/poddisruptionbudgets.yaml
kubectl apply -f k8s/event-streaming.yaml
kubectl -n ssd-lab get pods -w   # wait until all Running
kubectl -n ssd-lab get networkpolicy
# OR the Helm route instead of the plain manifests:
helm install campus k8s/helm --namespace ssd-lab --create-namespace
helm template campus k8s/helm > reports/evidence-phase7/helm-rendered.yaml
# kube-bench (CIS check, live proof):
docker run --rm --pid=host -v /etc:/etc:ro aquasec/kube-bench:latest run \
  --targets node | tee reports/evidence-phase7/kube-bench.txt
# Kyverno (install ONE policy engine only):
kubectl apply -f https://github.com/kyverno/kyverno/releases/download/v1.13.0/install.yaml
kubectl apply -f k8s/policies/kyverno/
kubectl -n ssd-lab run bad --image=nginx:latest --restart=Never
# ^ must be DENIED (block-:latest + require-non-root). Then:
kubectl -n ssd-lab delete pod bad --ignore-not-found
# Teardown after the demo:
helm uninstall campus 2>/dev/null; kubectl delete -f k8s/ || true
minikube stop
```

## 5. Terraform + Vault

```bash
cd iac/terraform
terraform init        # creates .terraform.lock.hcl (does not exist yet)
terraform fmt -check; terraform validate; terraform plan
terraform apply       # provisions namespace, PVCs, StatefulSets, NetworkPolicies
cd ../vault
vault server -config=vault.hcl &     # 127.0.0.1:8200, file storage
export VAULT_ADDR=http://127.0.0.1:8200
vault operator init -key-shares=5 -key-threshold=3   # ONCE — store the 5 keys safely
vault operator unseal   # x3 (any 3 of the 5 keys)
./setup-vault.sh && ./setup-kafka-scram.sh && ./setup-pulsar-jwt.sh && ./setup-redis-password.sh
vault kv get secret/campus/redis   # verify a dynamic secret reads back
```

## 6. Monitoring — Prometheus / Grafana / Loki / Falco

```bash
# Prometheus + Grafana (Docker):
docker run -d --name prometheus -p 9090:9090 \
  -v $PWD/monitor/prometheus:/etc/prometheus prom/prometheus \
  --config.file=/etc/prometheus/prometheus.yml
docker run -d --name grafana -p 3000:3000 grafana/grafana
# Import monitor/grafana/platform-overview.json + security-events.json
# (Grafana UI: Dashboards -> Import). Data source: Prometheus http://127.0.0.1:9090
# Loki + Promtail:
docker run -d --name loki -p 3100:3100 \
  -v $PWD/monitor/loki/loki-config.yaml:/etc/loki/local-config.yaml grafana/loki
docker run -d --name promtail -v $PWD/monitor/loki/promtail-config.yaml:/etc/promtail/config.yml \
  -v /var/log:/var/log grafana/promtail
# Falco (runtime rules):
docker run -d --name falco --privileged \
  -v /var/run/docker.sock:/host/var/run/docker.sock \
  -v $PWD/monitor/falco/falco-rules.yaml:/etc/falco/falco_rules.local.yaml \
  falcosecurity/falco:latest
# Trigger a Falco alert on purpose: run the exploit against the hardened
# service and watch Falco + the Grafana security dashboard.
```

## 7. AI/ML anomaly model

```bash
source .venv/bin/activate
python3 src/ml/anomaly_model.py            # seed 42 (reported run)
python3 src/ml/anomaly_model.py --seed 7   # stability check
# Expected (synthetic data): seed 42 precision 1.0000, recall 0.9667, F1 0.9831
# To evaluate on real traffic, replace generate_dataset() with a reader
# over the Loki/Prometheus aggregates — see src/ml/README.md.
```

## 8. CI — first GitHub run

```bash
git add -A && git commit -m "SSD Lab Final — Phases 1-7" && git push
# GitHub Actions runs .github/workflows/ci.yml, dast.yml, deploy.yml.
# Before the first run, set repo secrets: SONAR_HOST_URL, SONAR_TOKEN,
# KUBECONFIG_B64. The first green run happens on GitHub, not here.
```

## 9. Evidence to capture (save under reports/evidence-phase7/)

- 00-versions.txt, trivy-greet.txt, trivy-streaming.txt
- kubectl get pods/services/networkpolicy output
- helm-rendered.yaml, kube-bench.txt
- Kyverno denial output (the `kubectl run bad` rejection)
- terraform plan/apply output, vault kv get output
- Grafana dashboard screenshots (platform overview + security events)
- Flask /metrics output, pentest re-run output
- ML run output (already in reports/03-ml-run-output.txt)

## 10. Demo-day order (26 Dec — see docs/07-demo-runbook.md)

1. Cluster/services up, all pods healthy, events seeded.
2. Red team: vulnerable exploit live (HTTP 200 + flag).
3. Blue team: hardened service (HTTP 400), Falco alert, Grafana spike.
4. Kafka/Pulsar/Redis live outputs + dashboards.
5. Terraform/Vault + CI pipeline walk-through (screens, not a live apply).
6. If anything fails live: say so plainly, show the saved evidence, move on.
