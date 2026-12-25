# Phase 4 — CIS Benchmark Compliance Report

**Project:** CYC386 Secure Software Design & Development — SSD Lab Final Project (Fall 2026)
**Phase:** Phase 4 — Docker Containerization & Kubernetes Orchestration + Policy Enforcement
**Team:** Zohaib Ahmad Tariq (FA23-BCT-054) + Muhammad Naeem (FA23-BCT-027)
**Date:** 23 December 2026
**Benchmarks mapped:** CIS Docker Benchmark v1.7.0 and CIS Kubernetes Benchmark v1.9.0

## 1. How to read this report — and what it is NOT

This report maps each applicable CIS control to the artefacts in this repository
(`docker/`, `k8s/`) and states its status honestly:

| Status | Meaning |
|---|---|
| IMPLEMENTED | The control is written into the manifests / Dockerfiles in this repo. |
| PARTIAL | The control is written in but has a known gap, listed in the row. |
| NOT APPLICABLE | The control does not apply to this lab setup (reason given). |
| NOT VERIFIED | The control can only be proven by a live run or scan, which did not happen here. |

**What did NOT happen on this machine — stated plainly:**

- No Docker image was built or run here (this machine cannot start Docker containers).
- No Kubernetes cluster was created (no minikube here), so no manifest was applied,
  no pod ever ran, and no admission policy ever enforced anything here.
- **No kube-bench run was performed.** No kube-bench, Trivy, or any other scanner
  output exists for this project, and none is claimed anywhere in this report.
  Any control whose proof is a live scan is therefore marked NOT VERIFIED, even
  when the matching configuration is written in the manifests.
- The validation that DID happen is static only: every YAML file was parsed with
  python3 + PyYAML 6.0.1, every Dockerfile was checked against the hardening
  checklist, and every workload pod was checked for the PSS-restricted fields.
  Full log: `reports/04-validation-log.txt` — **159 checks, 159 PASS, 0 FAIL**.

The student must run the live verification on his WSL Ubuntu laptop before the
26 Dec 2026 demo. The exact commands are in `k8s/README.md` ("Phase 4 runbook").

## 2. Scope of the mapped system

| Component | Image (pinned) | Where defined |
|---|---|---|
| greet-service (Flask + hardened C helper, A3) | `campus-greet-service:1.0` | `docker/greet-service/Dockerfile`, `k8s/greet-service.yaml` |
| event-streaming workers (Kafka/Pulsar producers, consumers, monitor) | `campus-event-streaming:1.0` | `docker/event-streaming/Dockerfile`, `k8s/event-streaming.yaml` |
| Kafka, KRaft, 1 replica | `apache/kafka:3.8.0` | `k8s/kafka-statefulset.yaml` |
| Pulsar standalone, 1 replica | `apachepulsar/pulsar:3.3.2` | `k8s/pulsar-statefulset.yaml` |
| Redis, AUTH, AOF, 1 replica | `redis:7.4` | `k8s/redis-statefulset.yaml` |
| Namespace `ssd-lab`, PSS `restricted` enforced | — | `k8s/namespace.yaml` |
| RBAC (least privilege) | — | `k8s/serviceaccounts.yaml`, `k8s/rbac.yaml` |
| NetworkPolicies (default-deny + explicit allows) | — | `k8s/networkpolicies.yaml` |
| PodDisruptionBudget (greet-service only) | — | `k8s/poddisruptionbudgets.yaml` |
| Policy-as-Code: Kyverno (primary) | — | `k8s/policies/kyverno/clusterpolicies.yaml` |
| Policy-as-Code: OPA Gatekeeper (alternative engine) | — | `k8s/policies/gatekeeper/` |
| Helm chart (one-command deploy) | — | `k8s/helm/` |

Service topology (Kafka 3.8.0 / Pulsar 3.3.2 / Redis 7.4) is unchanged from
`docker/docker-compose.yml` (A4). All services are `ClusterIP` only; nothing is
exposed via NodePort or LoadBalancer. Demo access is via `kubectl port-forward`.

## 3. CIS Docker Benchmark v1.7.0 — mapping

| Control | Description | Status | Evidence (file : line) |
|---|---|---|---|
| 2.1 | Run the Docker daemon as a non-root user / use rootless mode where possible | NOT APPLICABLE | Lab runs on the student's laptop with the default Docker Engine install; rootless mode is out of scope for this lab. |
| 3.1–3.3 | Verify Docker daemon configuration (TLS, authorization plugin, log level) | NOT VERIFIED | Daemon-side settings live on the student's laptop, not in this repo. Must be checked there with `docker info` / daemon.json. No scan was run here. |
| 4.1 | Create a user for the container (do not run as root) | IMPLEMENTED | `docker/event-streaming/Dockerfile:47` (`USER appuser`); `docker/greet-service/Dockerfile` (USER appuser, same pattern); `docker/docker-compose.override.yml:27` (`user: "10001:10001"` on every service). |
| 4.2 | Use trusted base images | PARTIAL | Base images are official pinned images (`python:3.12-slim`, `apache/kafka:3.8.0`, `apachepulsar/pulsar:3.3.2`, `redis:7.4`). No image-signature verification (Docker Content Trust / cosign) is configured — gap noted. |
| 4.5 | Do not use privileged containers | IMPLEMENTED | No `privileged: true` anywhere; `docker/docker-compose.override.yml:29-32` drops ALL caps + `no-new-privileges:true` on every service. |
| 4.6 | Do not mount sensitive host directories | IMPLEMENTED | No host-path mounts in either compose file; only named volumes (`kafka-data`, `pulsar-data`, `redis-data`) and `tmpfs` mounts. |
| 4.7 | Do not run containers with the `--privileged` flag / do not share the host network | IMPLEMENTED | No `network_mode: host` in either compose file; `campus-net` is `internal: true` (`docker/docker-compose.yml`, `networks:` section). |
| 4.9 | Use specific image tags, never `:latest` | IMPLEMENTED | All images pinned: `docker/docker-compose.yml` (`apache/kafka:3.8.0`, `apachepulsar/pulsar:3.3.2`, `redis:7.4`); `docker/docker-compose.override.yml:86,107,129,149,171,191` (`campus-*:1.0`); `docker/event-streaming/Dockerfile` (`python:3.12-slim`). |
| 4.10 | Do not use the `ADD` instruction for remote URLs | IMPLEMENTED | Both Dockerfiles use `COPY` only; validation log confirms no `ADD` of a remote URL. |
| 5.1 | Restrict container capabilities (`--cap-drop=ALL`) | IMPLEMENTED | `docker/docker-compose.override.yml:29-30` (`cap_drop: [ALL]` in the shared `x-hardening` anchor, applied to all 9 services). |
| 5.2 | Enable read-only root filesystem | IMPLEMENTED | `docker/docker-compose.override.yml:28` (`read_only: true`, all services) with `tmpfs` on `/tmp` (`:33-36`). |
| 5.3 | Do not use the host's network namespace / IPC / PID | IMPLEMENTED | No `network_mode`, `pid: host`, or `ipc: host` in either compose file. |
| 5.4 | Do not share the host's process namespace | IMPLEMENTED | Same as 5.3 — no host namespaces are shared. |
| 5.5 | Do not mount the Docker socket inside a container | IMPLEMENTED | No `/var/run/docker.sock` mount in either compose file. |
| 5.9 | Do not use the default bridge network | IMPLEMENTED | All services on the user-defined `campus-net` network; no service uses the default bridge. |
| 5.10 | Limit container resources (CPU / memory) | IMPLEMENTED | `docker/docker-compose.override.yml:38-45` (limits + reservations anchor, applied to all services). |
| 5.12 | Use on-failure restart policy / healthchecks | PARTIAL | Healthchecks added for kafka, pulsar, redis and greet-service (`docker/docker-compose.override.yml:49,60,71,96`). The two long-running consumers have no healthcheck by design (they expose no HTTP endpoint; liveness is the process itself). |
| 5.25 | Restrict the container's ability to acquire new privileges | IMPLEMENTED | `docker/docker-compose.override.yml:32` (`security_opt: no-new-privileges:true`, all services). |
| 5.26 | Use seccomp / AppArmor profiles | PARTIAL | Compose does not set a seccomp profile (Docker default seccomp applies). The k8s manifests set `seccompProfile: RuntimeDefault` on every pod (see §4, 5.2.2). |
| 5.29 | Do not use environment variables for secrets at build time; do not bake secrets into images | IMPLEMENTED | No secret in either Dockerfile (validation log); Redis password comes only from the `.env` file via `env_file` (`docker/docker-compose.override.yml`, e.g. producer/consumer/monitor services) and `${REDIS_PASSWORD:?…}` in `docker/docker-compose.yml`. `.env` is git-ignored and not submitted. |
| 5.31 | Use multi-stage builds | IMPLEMENTED | `docker/event-streaming/Dockerfile` (build stage `python:3.12-slim` + runtime stage); `docker/greet-service/Dockerfile` (build + runtime stages). |
| 6.1 | Image vulnerability scanning (Trivy) | NOT VERIFIED | No Trivy scan was run here (no Docker, no image to scan). To be run on the student's laptop: `trivy image campus-event-streaming:1.0` — see `k8s/README.md` runbook. |
| 7.x | Docker daemon / host hardening (auditd, file permissions on daemon files) | NOT APPLICABLE | Host-level daemon controls belong to the laptop's Docker install, not to this project repo. |

## 4. CIS Kubernetes Benchmark v1.9.0 — mapping

### 4.1 Control plane (sections 1.x–3.x)

| Control | Description | Status | Evidence (file : line) |
|---|---|---|---|
| 1.2.x / 2.x / 3.x | API server, etcd, controller-manager and scheduler flags (TLS, auth, audit logging, encryption at rest) | NOT VERIFIED | These are control-plane settings of the cluster the student creates (minikube on his laptop). They are not set by any manifest in this repo, and no cluster existed here to scan with kube-bench. Must be checked on the laptop after `minikube start` (see runbook). |
| 1.2.21 | Ensure the `--audit-log-path` / audit policy is configured | NOT VERIFIED | Same as above — cluster-level, no live cluster here. |

### 4.2 Pod Security (section 5.2) — the core of this phase

| Control | Description | Status | Evidence (file : line) |
|---|---|---|---|
| 5.2.1 | Ensure the Pod Security Standards admission controller is configured (restricted) | IMPLEMENTED | `k8s/namespace.yaml:16` (`pod-security.kubernetes.io/enforce: restricted`, v1.31; audit + warn also `restricted`). |
| 5.2.2 | Ensure seccomp profile is set (RuntimeDefault) | IMPLEMENTED | Pod level: `k8s/greet-service.yaml:46-47`, `k8s/event-streaming.yaml:48-49`, `k8s/kafka-statefulset.yaml:83-84`, `k8s/pulsar-statefulset.yaml:66-67`, `k8s/redis-statefulset.yaml:61-62`; container level on every container, e.g. `k8s/greet-service.yaml:69-70`. Enforced by Kyverno `k8s/policies/kyverno/clusterpolicies.yaml:205-217` (require-seccomp). |
| 5.2.3 | Ensure containers do not run with `allowPrivilegeEscalation: true` | IMPLEMENTED | Every container, e.g. `k8s/greet-service.yaml:62`, `k8s/kafka-statefulset.yaml:113,145`, `k8s/redis-statefulset.yaml:83`; enforced by Kyverno `k8s/policies/kyverno/clusterpolicies.yaml:97-108`. |
| 5.2.4 | Ensure containers do not run as root (runAsNonRoot) | IMPLEMENTED | Pod level: `k8s/greet-service.yaml:42`, `k8s/event-streaming.yaml:44`, `k8s/kafka-statefulset.yaml:79`, `k8s/redis-statefulset.yaml:57`; container level e.g. `k8s/greet-service.yaml:64`; enforced by Kyverno `k8s/policies/kyverno/clusterpolicies.yaml:40-47` and Gatekeeper `k8s/policies/gatekeeper/constrainttemplates.yaml:32-37`. |
| 5.2.5 | Ensure containers do not run with privileged (`privileged: true`) | IMPLEMENTED | No `privileged:` field is set anywhere (defaults to false); PSS `restricted` on the namespace rejects it if added. |
| 5.2.6 | Ensure containers do not run with `runAsUser: 0` | IMPLEMENTED | `runAsUser: 10001` on all app/broker pods (e.g. `k8s/greet-service.yaml:43`); `runAsUser: 999` for Redis (`k8s/redis-statefulset.yaml:58`). No `runAsUser: 0` anywhere. |
| 5.2.7 / 5.2.8 | Ensure containers drop ALL capabilities and do not add any | IMPLEMENTED | Every container, e.g. `k8s/greet-service.yaml:67-68` (`drop: ["ALL"]`), `k8s/event-streaming.yaml:71`, `k8s/kafka-statefulset.yaml:119,151`, `k8s/pulsar-statefulset.yaml:90`, `k8s/redis-statefulset.yaml:89`; enforced by Kyverno `k8s/policies/kyverno/clusterpolicies.yaml:97-108` and Gatekeeper `k8s/policies/gatekeeper/constrainttemplates.yaml:74-78`. |
| 5.2.9 | Ensure containers use a read-only root filesystem | IMPLEMENTED | Every container, e.g. `k8s/greet-service.yaml:63`, `k8s/event-streaming.yaml:66`, `k8s/kafka-statefulset.yaml:114,146`, `k8s/pulsar-statefulset.yaml:85`, `k8s/redis-statefulset.yaml:84`; writable paths are `emptyDir` tmpfs (`/tmp`, `/pulsar/logs`); enforced by Kyverno `k8s/policies/kyverno/clusterpolicies.yaml:67-76` and Gatekeeper `k8s/policies/gatekeeper/constrainttemplates.yaml:55-56`. |
| 5.2.10 | Ensure containers do not use host namespaces (hostNetwork/hostPID/hostIPC) | IMPLEMENTED | No `hostNetwork`, `hostPID`, or `hostIPC` field in any manifest (PSS `restricted` also rejects them). |
| 5.2.11 | Ensure containers do not mount host paths (hostPath) | IMPLEMENTED | No `hostPath` volume in any manifest; only PVCs and `emptyDir`. |
| 5.2.12 | Ensure containers do not run with `imagePullPolicy: Always` against mutable tags | IMPLEMENTED | All images pinned and `imagePullPolicy: IfNotPresent` (e.g. `k8s/greet-service.yaml:50`); no `:latest` image anywhere (validation log). |

### 4.3 RBAC, ServiceAccounts, secrets (section 5.1)

| Control | Description | Status | Evidence (file : line) |
|---|---|---|---|
| 5.1.1 | Ensure least-privilege RBAC is used | IMPLEMENTED | One namespace-scoped `Role` only, read-only, limited to two named resources: `k8s/rbac.yaml:15-22` (`resources: ["secrets","configmaps"]`, `resourceNames: ["redis-auth","redis-config"]`, `verbs: ["get"]`). No `ClusterRole` / `ClusterRoleBinding` anywhere. |
| 5.1.5 | Ensure the default ServiceAccount is not used | IMPLEMENTED | Five dedicated ServiceAccounts: `k8s/serviceaccounts.yaml` (greet-service, event-streaming, kafka, pulsar, redis); every pod sets `serviceAccountName` (e.g. `k8s/greet-service.yaml:39`). |
| 5.1.6 | Ensure ServiceAccount tokens are not auto-mounted where not needed | IMPLEMENTED | `automountServiceAccountToken: false` on every ServiceAccount (`k8s/serviceaccounts.yaml:23,32,41,50,59`) and on every pod spec (e.g. `k8s/greet-service.yaml:40`, `k8s/redis-statefulset.yaml:55`). |
| 5.1.2 / 5.1.3 | Ensure secrets are encrypted at rest / not stored in etcd in plaintext | PARTIAL | Secrets hold PLACEHOLDER values only (`k8s/secrets.yaml`, `CHANGE-ME-*`) and are passed via `secretKeyRef` (e.g. `k8s/redis-statefulset.yaml:71-75`), never in image layers or ConfigMaps. But etcd encryption at rest is a cluster setting (minikube default: not encrypted) and was not verified — gap to close in Phase 5 (Vault). |
| 5.1.4 | Ensure secrets are not stored in environment variables in plain text in manifests | IMPLEMENTED | No literal password appears in any manifest; passwords are referenced with `valueFrom.secretKeyRef` only. |

### 4.4 Network, resources, availability (sections 5.3, 5.7)

| Control | Description | Status | Evidence (file : line) |
|---|---|---|---|
| 5.3.1 | Ensure NetworkPolicies are defined (default-deny + explicit allows) | IMPLEMENTED | `k8s/networkpolicies.yaml:31-38` (default-deny-all, Ingress+Egress, all pods) + `allow-dns` (`:46`) + per-service allows (`:71` greet, `:103` kafka, `:144` pulsar, `:180` redis, `:214` event-streaming). Caveat: minikube's default CNI does not enforce NetworkPolicies — the runbook starts minikube with the Cilium CNI. |
| 5.3.2 | Ensure Services use ClusterIP (no unnecessary NodePort/LoadBalancer exposure) | IMPLEMENTED | Every Service is `type: ClusterIP` (e.g. `k8s/greet-service.yaml`, `k8s/kafka-statefulset.yaml`, `k8s/redis-statefulset.yaml`). Demo access is `kubectl port-forward` only. |
| 5.7.x | Ensure resource requests and limits are set on all containers | IMPLEMENTED | Every container has requests + limits, e.g. `k8s/greet-service.yaml:71-76`, `k8s/event-streaming.yaml:74-79`, `k8s/kafka-statefulset.yaml:154-159`, `k8s/redis-statefulset.yaml:92-97`; enforced by Kyverno `k8s/policies/kyverno/clusterpolicies.yaml:171-183` and Gatekeeper `k8s/policies/gatekeeper/constrainttemplates.yaml` (K8sRequireResourceLimits). |
| 5.7.x | Ensure liveness / readiness probes are set | PARTIAL | Probes on greet-service (`k8s/greet-service.yaml`, liveness + readiness, HTTP `/`), Kafka (TCP 9092), Pulsar (HTTP `/admin/v2/brokers/health`), Redis (AUTH + PING). The two consumer Deployments have no probe — they expose no HTTP endpoint; a probe would need a sidecar or a TCP check on a port that does not exist. |
| 5.7.x | Ensure PodDisruptionBudgets exist for highly-available workloads | PARTIAL | PDB for greet-service only (`k8s/poddisruptionbudgets.yaml:20`, `minAvailable: 1`, 2 replicas). Deliberately NO PDB on the 1-replica StatefulSets/consumers: `minAvailable: 1` on a single replica blocks every voluntary eviction, including node drains. |

### 4.5 Policy-as-Code (brief §5 item 3)

| Control | Description | Status | Evidence (file : line) |
|---|---|---|---|
| Policy enforcement | Kyverno ClusterPolicies enforce non-root, read-only root FS, drop ALL caps, no `:latest`, resource limits, seccomp | IMPLEMENTED | `k8s/policies/kyverno/clusterpolicies.yaml` — 6 ClusterPolicies, `validationFailureAction: Enforce` on each. |
| Policy enforcement (alternative engine) | OPA Gatekeeper ConstraintTemplates + Constraints enforce the same five rules | IMPLEMENTED | `k8s/policies/gatekeeper/constrainttemplates.yaml` (5 templates, Rego) + `k8s/policies/gatekeeper/constraints.yaml` (5 Constraints, `enforcementAction: deny`, namespace `ssd-lab`). |
| Engine choice | Only ONE engine may be live at a time | NOT VERIFIED | Installing both Kyverno and Gatekeeper would double-check every admission. The runbook installs Kyverno only; Gatekeeper is the documented alternative. Neither was installed here (no cluster). |

### 4.6 Image and supply chain

| Control | Description | Status | Evidence (file : line) |
|---|---|---|---|
| Pinned images, no `:latest` | All workload images use immutable pinned tags | IMPLEMENTED | `k8s/greet-service.yaml:50` (`campus-greet-service:1.0`), `k8s/kafka-statefulset.yaml:131` (`apache/kafka:3.8.0`), `k8s/pulsar-statefulset.yaml:70` (`apachepulsar/pulsar:3.3.2`), `k8s/redis-statefulset.yaml:65` (`redis:7.4`); Helm defaults `k8s/helm/values.yaml` (images section, all pinned). |
| Image scanning (Trivy) | Scan every image before deployment | NOT VERIFIED | No image exists here to scan. Runbook step on the laptop. |
| Image signing / admission | Verify signatures at admission (cosign / Kyverno verifyImages) | NOT APPLICABLE | Out of scope for this lab; no signing infrastructure exists. Noted as a future hardening step, not claimed. |

## 5. Known gaps and limitations (do not hide these)

1. **Nothing was executed here.** No image built, no pod run, no policy enforced,
   no scan run. Every IMPLEMENTED row above means "written into the manifests",
   not "proven at run time". The live proof steps are in `k8s/README.md`.
2. **Kafka and Pulsar run PLAINTEXT in this lab** (no TLS, no SASL). This matches
   the A4 lab setup and is documented in `k8s/configmaps.yaml` (kafka-config note)
   and `docs/A4-security-notes.md`. A real deployment must use SASL_SSL + SCRAM
   and ACLs; a placeholder `kafka-auth` Secret is reserved for that migration.
3. **Event-streaming workers hard-code `127.0.0.1`** for the brokers and Redis
   (only `REDIS_PASSWORD` is env-driven). The k8s manifests wire the correct
   in-cluster endpoints as env vars, but the scripts will not read them until
   the small Phase 3 follow-up lands (see `k8s/README.md`, "Known limitation").
   Until then the event-streaming Deployments/Jobs are design-only.
4. **Non-root Kafka/Pulsar runs are unproven.** The StatefulSets run the brokers
   as uid 10001 with `fsGroup` on the PVC. This is a design decision, not a
   verified run — the student must confirm the brokers start on his laptop.
5. **NetworkPolicies need an enforcing CNI.** Minikube's default CNI ignores
   them; the runbook starts minikube with Cilium.
6. **Secrets are static placeholders** (`CHANGE-ME-*`). Real values must be set
   at deploy time; Phase 5 replaces them with Vault dynamic secrets. etcd
   encryption at rest is unverified.
7. **No image scanning, no kube-bench, no Trivy output exists.** Do not present
   any scan result for this phase — there is none.
8. **Helm chart was not rendered or installed here** (no `helm` binary on this
   machine). Templates were checked for balanced `{{ }}` actions and the values
   file parses, but `helm template` / `helm install` must be run on the laptop.

## 6. Summary counts

| Benchmark | IMPLEMENTED | PARTIAL | NOT APPLICABLE | NOT VERIFIED |
|---|---|---|---|---|
| CIS Docker Benchmark v1.7.0 | 16 | 3 | 2 | 2 |
| CIS Kubernetes Benchmark v1.9.0 | 21 | 3 | 1 | 4 |
| **Total** | **37** | **6** | **3** | **6** |

NOT VERIFIED rows are all live-cluster / live-scan proofs that can only be
produced on the student's laptop. They are not failures of the manifests —
they are work still to be run, listed in the runbook in `k8s/README.md`.

## 7. Files referenced

- `docker/event-streaming/Dockerfile`, `docker/event-streaming/requirements.txt`
- `docker/docker-compose.override.yml` (hardened overlay; base `docker/docker-compose.yml` unchanged)
- `k8s/namespace.yaml`, `k8s/configmaps.yaml`, `k8s/secrets.yaml`
- `k8s/serviceaccounts.yaml`, `k8s/rbac.yaml`
- `k8s/greet-service.yaml`, `k8s/event-streaming.yaml`
- `k8s/kafka-statefulset.yaml`, `k8s/pulsar-statefulset.yaml`, `k8s/redis-statefulset.yaml`
- `k8s/networkpolicies.yaml`, `k8s/poddisruptionbudgets.yaml`
- `k8s/helm/` (Chart.yaml, values.yaml, templates/)
- `k8s/policies/kyverno/clusterpolicies.yaml`
- `k8s/policies/gatekeeper/constrainttemplates.yaml`, `k8s/policies/gatekeeper/constraints.yaml`
- `reports/04-validation-log.txt` (static validation: 159 PASS, 0 FAIL)
