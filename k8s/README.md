# k8s/ — TO BUILD (Phase 4, brief §6)

Status on 21 Dec 2026: EMPTY. Nothing here yet.

What belongs here (brief §5 items 5–6, §6 Phase 4, §9):
- Kubernetes manifests for the reused services: greet-service (Flask +
  hardened C helper), Kafka, Pulsar, Redis, and the monitoring stack.
- Helm charts for the same.
- Pod Security Standards (restricted), NetworkPolicies (default-deny +
  explicit allows), RBAC (least-privilege ServiceAccounts), CIS Kubernetes
  Benchmark checks.
- Policy-as-Code: Kyverno and/or OPA Gatekeeper policies (e.g. require
  non-root, read-only root filesystem, no `:latest`, resource limits).
- A compliance report mapping each manifest/policy to the CIS benchmarks.

Starting points already in this repo:
- `../docker/greet-service/Dockerfile` — hardened image definition (A3).
  NOTE: that Dockerfile was designed but never executed (Docker was
  unavailable on the A3 lab machine).
- `../docker/docker-compose.yml` — service topology to translate into
  manifests (A4). NOTE: the Compose file was never executed either; the
  same topology ran with local binaries.
- `../src/event-streaming/` and `../src/binary-exploit/` — the workloads
  these manifests will deploy.

Build order (see Kickoff Plan): Phase 4 runs on 25 Dec, after the Phase 3
code is hardened. Do not write manifests before the services they deploy
are final.

---

# Phase 4 — DONE (23 Dec 2026): what was built, and the runbook for the laptop

Status: manifests, Helm chart, policies and the CIS compliance report are
written and statically validated (see `../reports/04-validation-log.txt`:
159 checks, 159 PASS, 0 FAIL). **Nothing was built, run or deployed on the
machine that wrote them** — it cannot start Docker containers and cannot
run minikube. Every step below must be run by the student on his WSL
Ubuntu laptop, in order.

## Files delivered in Phase 4

- `namespace.yaml` — namespace `ssd-lab`, PSS `restricted` enforced.
- `configmaps.yaml` — Kafka / Pulsar / Redis / event-streaming config (no secrets).
- `secrets.yaml` — PLACEHOLDER values only (`CHANGE-ME-*`). Replace before applying.
- `serviceaccounts.yaml`, `rbac.yaml` — one SA per workload, one read-only Role.
- `greet-service.yaml` — Deployment (2 replicas) + ClusterIP Service.
- `event-streaming.yaml` — kafka-consumer + pulsar-consumer Deployments;
  kafka-producer, pulsar-producer, monitor as one-shot Jobs.
- `kafka-statefulset.yaml` — KRaft, 1 replica, PVC 5Gi, headless Service.
- `pulsar-statefulset.yaml` — standalone, 1 replica, PVC 5Gi.
- `redis-statefulset.yaml` — AUTH from Secret, AOF, PVC 2Gi.
- `networkpolicies.yaml` — default-deny-all + allow-dns + per-service allows.
- `poddisruptionbudgets.yaml` — PDB for greet-service only (see the file header
  for why the 1-replica workloads have none).
- `helm/` — Chart `campus-event-monitoring` v1.0.0; one-command deploy.
- `policies/kyverno/clusterpolicies.yaml` — 6 ClusterPolicies (Enforce).
- `policies/gatekeeper/` — ConstraintTemplates + Constraints (the alternative
  engine; install Kyverno OR Gatekeeper, never both).
- `../reports/04-cis-compliance-report.md` — CIS Docker v1.7 + CIS K8s v1.9 mapping.
- `../docker/event-streaming/Dockerfile` + `requirements.txt` (pinned deps),
  `../docker/docker-compose.override.yml` (hardened overlay: non-root,
  read-only FS, drop ALL caps, no-new-privileges, limits, healthchecks).

## KNOWN LIMITATION — read before deploying the event-streaming workers

The scripts in `src/event-streaming/` hard-code `127.0.0.1` for Kafka,
Pulsar and Redis (only `REDIS_PASSWORD` is read from the environment).
The k8s manifests already pass the correct in-cluster endpoints as env
vars (`KAFKA_BOOTSTRAP`, `PULSAR_SERVICE_URL`, `REDIS_HOST` in
`configmaps.yaml` / `event-streaming-config`), but the scripts will ignore
them and try to connect to localhost inside their own pod — and fail.

Fix (one line per script, Phase 3 follow-up, in `src/event-streaming/`):

```python
# kafka_producer.py / kafka_consumer.py
BOOTSTRAP = os.environ.get("KAFKA_BOOTSTRAP", "127.0.0.1:9092")
# pulsar_producer.py / pulsar_consumer.py
SERVICE_URL = os.environ.get("PULSAR_SERVICE_URL", "pulsar://127.0.0.1:6650")
# kafka_consumer.py / pulsar_consumer.py / monitor.py  (get_redis)
return redis.Redis(host=os.environ.get("REDIS_HOST", "127.0.0.1"), port=6379,
                   password=os.environ.get("REDIS_PASSWORD"), decode_responses=True)
```

(`os` is already imported in the consumers and monitor; add `import os` to
the two producers.) Until that change lands, the event-streaming
Deployments/Jobs are design-only — deploy Kafka/Pulsar/Redis and
greet-service first, then the workers.

## Runbook — laptop (WSL Ubuntu), in order

```bash
# 0. From the repo root. Set the real Redis password (never commit .env).
cd ~/ssd-lab-final
cp docker/.env.example docker/.env   # then edit docker/.env, set REDIS_PASSWORD

# 1. Start minikube WITH an enforcing CNI (the default CNI ignores
#    NetworkPolicies, so the policies in networkpolicies.yaml would be
#    silently unenforced without this).
minikube start --driver=docker --cni=cilium --cpus=4 --memory=8192

# 2. Build the two app images and load them into minikube.
docker build -f docker/greet-service/Dockerfile -t campus-greet-service:1.0 .
docker build -f docker/event-streaming/Dockerfile -t campus-event-streaming:1.0 .
minikube image load campus-greet-service:1.0
minikube image load campus-event-streaming:1.0

# 3. Scan the images (CIS Docker 6.1 — no scan exists yet).
trivy image campus-greet-service:1.0
trivy image campus-event-streaming:1.0

# 4a. Deploy with plain manifests (OR 4b, not both).
kubectl apply -f k8s/namespace.yaml
kubectl create secret generic redis-auth -n ssd-lab \
    --from-literal=password="$(grep '^REDIS_PASSWORD=' docker/.env | cut -d= -f2-)" \
    --dry-run=client -o yaml | kubectl apply -f -   # replaces the placeholder Secret
kubectl apply -f k8s/configmaps.yaml
kubectl apply -f k8s/secrets.yaml        # skip if the real redis-auth above was created
kubectl apply -f k8s/serviceaccounts.yaml k8s/rbac.yaml
kubectl apply -f k8s/kafka-statefulset.yaml k8s/pulsar-statefulset.yaml k8s/redis-statefulset.yaml
kubectl apply -f k8s/greet-service.yaml
kubectl apply -f k8s/networkpolicies.yaml k8s/poddisruptionbudgets.yaml
# event-streaming only AFTER the 127.0.0.1 fix above is in src/ and rebuilt:
kubectl apply -f k8s/event-streaming.yaml

# 4b. OR deploy with Helm (one command, same stack).
helm install campus k8s/helm \
    --set redis.password="$(grep '^REDIS_PASSWORD=' docker/.env | cut -d= -f2-)"
helm template k8s/helm   # dry-run render first, if you want to inspect it

# 5. Verify the stack.
kubectl -n ssd-lab get pods,svc,pvc
kubectl -n ssd-lab get pods -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.spec.securityContext.runAsNonRoot}{"\n"}{end}'
kubectl -n ssd-lab describe pod -l app.kubernetes.io/component=kafka | grep -i -E 'ready|status'

# 6. Run the demo flow.
kubectl -n ssd-lab create job kafka-producer-run --from=cronjob/kafka-producer 2>/dev/null \
    || kubectl -n ssd-lab create job kafka-producer-run --from=job/kafka-producer
kubectl -n ssd-lab create job pulsar-producer-run --from=job/pulsar-producer
kubectl -n ssd-lab create job monitor-run --from=job/monitor
kubectl -n ssd-lab logs job/monitor-run
kubectl -n ssd-lab port-forward svc/greet-service 5000:5000   # then open http://127.0.0.1:5000

# 7. CIS Kubernetes Benchmark check (kube-bench) — no result exists yet.
minikube ssh -- 'docker run --rm -v /var/lib/minikube:/var/lib/minikube:ro \
  -v /etc:/etc:ro aquasec/kube-bench:latest run --targets node' | tee reports/evidence-phase4/kube-bench.txt

# 8. Policy enforcement (Kyverno — install ONE engine only).
kubectl apply -f https://github.com/kyverno/kyverno/releases/download/v1.13.0/install.yaml
kubectl apply -f k8s/policies/kyverno/
kubectl -n ssd-lab run bad --image=nginx:latest --restart=Never
# ^ must be DENIED (block-latest-images + require-non-root). Then:
kubectl -n ssd-lab delete pod bad --ignore-not-found
# Gatekeeper alternative (do NOT install alongside Kyverno):
# kubectl apply -f https://raw.githubusercontent.com/open-policy-agent/gatekeeper/master/deploy/gatekeeper.yaml
# kubectl apply -f k8s/policies/gatekeeper/constrainttemplates.yaml
# kubectl apply -f k8s/policies/gatekeeper/constraints.yaml

# 9. Teardown (after the demo).
helm uninstall campus 2>/dev/null; kubectl delete -f k8s/ || true
minikube stop
```

## Verification status (honest)

| Check | Status |
|---|---|
| All YAML parses (PyYAML) | DONE — 159 static checks PASS, 0 FAIL (`../reports/04-validation-log.txt`) |
| Docker build / Trivy scan | NOT DONE — needs the laptop |
| `helm template` render | NOT DONE — no helm binary here (templates brace-checked only) |
| `kubectl apply` / pods Running | NOT DONE — needs minikube on the laptop |
| kube-bench run | NOT DONE — no cluster here |
| Kyverno/Gatekeeper install + rejection test | NOT DONE — needs the laptop |
| Non-root Kafka/Pulsar start (uid 10001 + fsGroup) | NOT VERIFIED — design decision, confirm on the laptop |
| Event-streaming workers in-cluster | FIXED 23 Dec 2026 — broker/Redis hosts are now env-driven (`KAFKA_BOOTSTRAP`, `PULSAR_SERVICE_URL`, `REDIS_HOST` in `src/event-streaming/*.py`, defaults 127.0.0.1); manifests already wire the in-cluster endpoints. Verify on the laptop with a live run. |
