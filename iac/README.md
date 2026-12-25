# iac/ — Terraform + HashiCorp Vault (Phase 5, brief §5 items 2 & 4, §6 Phase 5)

Campus Event Monitoring System — CYC386 SSD Lab Final.
Team: Zohaib Ahmad Tariq (FA23-BCT-054) + Muhammad Naeem (FA23-BCT-027).

## What is here

```
iac/
├── README.md                    # this file
├── VALIDATION-NOTE.md           # exactly what was (and was not) checked here
├── terraform/
│   ├── providers.tf             # kubernetes (local Minikube) + null + local only
│   ├── variables.tf             # all inputs, with descriptions, types, defaults, validation
│   ├── main.tf                  # namespace, PVCs, Kafka/Pulsar/Redis Deployments +
│   │                            # Services, NetworkPolicies, Vault-dependency note
│   ├── outputs.tf               # non-sensitive outputs only (no secrets, ever)
│   ├── terraform.tfvars.example # dummy / lab-local values only
│   └── LOCKFILE-NOTE.md         # why there is no .terraform.lock.hcl yet
└── vault/
    ├── vault.hcl                # listener 127.0.0.1:8200, file storage, UI on, seal commented (dev-only)
    ├── policies/
    │   ├── app-read.hcl         # app: read the three service secrets, nothing else
    │   ├── admin.hcl            # operator: manage secrets, auth, policies, leases
    │   ├── kafka.hcl            # SCRAM credential manager: kafka path only
    │   ├── pulsar.hcl           # JWT credential manager: pulsar path only
    │   └── redis.hcl            # Redis password manager: redis path only
    ├── setup-vault.sh           # one-time bootstrap: KV-v2, policies, K8s auth, audit log
    ├── setup-kafka-scram.sh     # Kafka SCRAM users in Vault + kafka-configs/ACL commands
    ├── setup-pulsar-jwt.sh      # Pulsar RSA keypair + JWTs in Vault (private key stays on laptop)
    ├── setup-redis-password.sh  # Redis password in Vault (replaces the A4 .env file)
    └── rotation-policy.md       # TTLs, lease durations, rotation, revocation, break-glass
```

## What this phase closes (from A4)

From `docs/A4-security-notes.md` §3 — the stated limitations of the A4 lab:

| A4 gap | Phase 5 fix |
| --- | --- |
| Redis password in a plain `.env` file | Password in Vault KV-v2 (`secret/campus/redis`), delivered by the Vault Agent Injector; no `.env` is used |
| Kafka PLAINTEXT, no authentication, no ACLs | SASL_SSL + SCRAM-SHA-512, per-client SCRAM users, ACLs one topic each |
| Pulsar authentication disabled | JWT authentication + authorisation on, token public key from Vault |
| No secret rotation | `rotation-policy.md`: 90-day rotation, revocation procedure, break-glass |
| Secrets in submitted files | Terraform never holds a secret value; only Vault addresses and key names appear in HCL |

## Secrets flow

```
                          ┌─────────────────────────────┐
                          │  HashiCorp Vault (laptop)   │
                          │  127.0.0.1:8200, KV-v2      │
                          │  secret/campus/redis        │
                          │  secret/campus/kafka/scram  │
                          │  secret/campus/pulsar/jwt   │
                          └──────────────┬──────────────┘
                                         │ Vault Agent Injector
                                         │ (K8s auth role
                                         │  campus-events-app,
                                         │  token TTL 1h)
                                         ▼
                    ┌────────────────────────────────────────┐
                    │  Kubernetes Secret "campus-secrets"    │
                    │  namespace campus-events (Minikube)    │
                    └──────┬──────────────┬──────────────┬───┘
                           │              │              │
              ┌────────────▼───┐ ┌────────▼──────┐ ┌────▼─────────┐
              │ Kafka pod      │ │ Pulsar pod    │ │ Redis pod    │
              │ SASL_SSL       │ │ TLS + JWT     │ │ --requirepass│
              │ SCRAM-SHA-512  │ │ token verified│ │ from Secret  │
              │ JAAS from      │ │ against Vault │ │              │
              │ /vault/secrets │ │ public key    │ │              │
              └────────────────┘ └───────────────┘ └──────────────┘
                           ▲              ▲              ▲
                           │  NetworkPolicy: only pods labelled
                           │  role=event-client may connect
                           │  (default-deny + explicit allows)
                    ┌──────┴──────────────┴──────────────┴───┐
                    │  greet-service + event-streaming       │
                    │  consumers (label role=event-client)   │
                    └────────────────────────────────────────┘
```

## Commands to run on the laptop (in order)

Prerequisites on the laptop: Minikube running (`minikube start`),
`kubectl` on the `minikube` context, Terraform >= 1.5, Vault binary,
`openssl`, and the Pulsar CLI if JWTs are issued locally. Everything is
localhost-only; nothing here contacts a cloud account.

### 1. Vault — start, initialise, unseal

```bash
cd iac/vault

# Production-style file-storage run (this file):
vault server -config=vault.hcl

# In a second terminal:
export VAULT_ADDR=http://127.0.0.1:8200
vault operator init -key-shares=5 -key-threshold=3   # ONCE — store the 5 keys safely
vault operator unseal   # x3 (any 3 of the 5 keys)
vault login <root token>   # first setup only; revoke it afterwards (see rotation-policy.md)

# Dev-mode alternative for a quick demo only (ignores vault.hcl, in-memory,
# auto-unsealed — never use for anything but a demo):
# vault server -dev -dev-root-token-id=dummy-dev-root-token
```

### 2. Vault — bootstrap + secrets

```bash
./setup-vault.sh            # KV-v2, policies, Kubernetes auth, audit log
./setup-kafka-scram.sh      # SCRAM users -> Vault; then run the kafka-configs.sh /
                            # kafka-acls.sh commands it prints against the broker
./setup-pulsar-jwt.sh       # RSA keypair (laptop only) + JWTs -> Vault
./setup-redis-password.sh "$(openssl rand -base64 24)"   # Redis password -> Vault
```

### 3. Vault Agent Injector (Minikube)

Install the injector so the annotations in `terraform/main.tf` work
(Helm is the supported route; the chart is fetched on the laptop):

```bash
helm repo add hashicorp https://helm.releases.hashicorp.com
helm install vault hashicorp/vault \
  --set "injector.enabled=true" \
  --set "server.enabled=false" \
  --set "injector.externalVaultAddr=http://host.minikube.internal:8200"
```

Vault itself runs on the laptop host (127.0.0.1:8200), not in the cluster —
`host.minikube.internal` is how Minikube pods reach the host. The
external Vault address must be reachable from the pods; verify with
`kubectl run -it --rm debug --image=busybox -- wget -qO- http://host.minikube.internal:8200/v1/sys/health`.

### 4. Terraform — provision the platform

```bash
cd ../terraform
cp terraform.tfvars.example terraform.tfvars   # edit if the laptop differs
terraform init      # creates .terraform.lock.hcl (see LOCKFILE-NOTE.md)
terraform fmt -check
terraform validate
terraform plan
terraform apply
```

Order matters: Vault (steps 1–3) BEFORE `terraform apply`. The
Deployments read credentials from the injected `campus-secrets` Secret;
applying first leaves the pods CrashLooping on the missing Secret — a
loud failure by design, so a pod never starts with a default password.

### 5. Verify on the laptop

```bash
kubectl -n campus-events get pods,svc,pvc
kubectl -n campus-events get networkpolicy
terraform output
# Redis:   kubectl -n campus-events exec deploy/redis -- redis-cli -a "$(vault kv get -field=password secret/campus/redis)" ping
# Kafka:   kafka-topics.sh --bootstrap-server localhost:9092 --list   (via port-forward)
# Pulsar:  pulsar-admin --admin-url http://localhost:8080 clusters list   (via port-forward)
```

### 6. TLS certificates (Pulsar/Kafka) — laptop step, not faked here

The Deployments enable SASL_SSL (Kafka) and JWT auth (Pulsar), but the
TLS certificates themselves are issued on the laptop (e.g. with
`openssl` or `mkcert` for localhost, or cert-manager in Minikube) and
mounted into the pods. This repo contains no certificate and no private
key, and none is invented here — see `VALIDATION-NOTE.md`.

## Honest status

| Item | Status | Evidence |
| --- | --- | --- |
| HCL files (providers, variables, main, outputs, tfvars example) | Written, manually syntax-checked here | `VALIDATION-NOTE.md` — brace/reference pass, no `terraform` binary here |
| `terraform fmt -check` / `terraform validate` | NOT run here — Terraform is not installed in this environment | Must run on the laptop (step 4 above) |
| `terraform plan` / `terraform apply` | NOT run — no Minikube here, no cloud account | Must run on the laptop |
| Vault server, unseal, setup scripts | NOT run here — no Vault binary here | Must run on the laptop (steps 1–2) |
| Vault Agent Injector | NOT installed here | Laptop step 3 |
| Kafka SCRAM users + ACLs, Pulsar JWTs, Redis password | Scripts written with DUMMY values only; no real credential exists | Laptop run generates real values |
| TLS certificates for SASL_SSL / Pulsar | Design only — no certs issued here | Laptop step 6 |
| NetworkPolicies, PVCs, Deployments | Written to match `docker/docker-compose.yml` (A4 topology) and the Phase 4 `k8s/` layout | `k8s/` was still empty when Phase 5 was written, so the manifests here are the reference the Phase 4 work should match |
| Modules layout | Flat layout chosen deliberately: one namespace, three services, shared labels — splitting into `modules/kafka` etc. would duplicate the shared wiring without adding clarity | — |

Design-only items are marked in the files themselves (comments starting
`NOTE:` / `DUMMY`). Nothing in this directory claims a run that did not
happen, and no grade or result is stated anywhere.
