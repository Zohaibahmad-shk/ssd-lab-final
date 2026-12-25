# VALIDATION-NOTE.md — Phase 5, CYC386 SSD Lab Final

Date written: 23 Dec 2026. Environment: this workspace (no Terraform, no
Vault, no Minikube, no kubectl — verified with `which terraform vault
kubectl minikube`, all absent).

## What WAS checked here (real checks, run in this environment)

1. **Terraform presence:** `which terraform` — not found. `terraform
   version` — command not found. No Terraform binary was downloaded and
   none was faked.
2. **Vault / kubectl / Minikube presence:** `which vault kubectl
   minikube` — all absent. No Vault server was started, no cluster exists
   here.
3. **HCL brace/paren/bracket balance:** a scripted pass over every `.tf`
   file in `iac/terraform/` counted `{`/`}`, `(`/`)`, `[`/`]` and
   heredoc delimiters (`<<-EOT` … `EOT`). Result on 23 Dec 2026: all four
   files balanced (net 0 on all three counts; 1 heredoc in `main.tf`,
   opened and closed correctly).
4. **HCL reference check (manual, by reading):** every
   `var.<name>` used in `main.tf`/`outputs.tf` is declared in
   `variables.tf`; every `kubernetes_*.<name>` reference resolves to a
   resource declared in the same file (`kubernetes_namespace.campus_events`,
   the three PVCs, the three Deployments/Services, the ServiceAccount,
   `null_resource.vault_ready`); every output refers to an existing
   resource attribute. No dangling references found.
5. **Shell script syntax:** `bash -n` on all four `vault/*.sh` scripts —
   all pass (23 Dec 2026). Scripts are also `chmod +x`.
6. **Vault policy syntax (manual):** each `policies/*.hcl` file was read
   for balanced braces and valid `path "..." { capabilities = [...] }`
   blocks. No `vault policy fmt` / `vault policy write` was run (no Vault
   binary here), so policy acceptance by a real Vault server is
   unverified.
7. **No real credentials:** grep for the dummy markers (10 `CHANGEME-...`
   occurrences across `vault/` and `terraform/`) shows every literal
   secret value in this directory is a placeholder or generated at run
   time by the scripts; the one other `password=` match is the JAAS
   template expression `password="{{ .Data.data.broker_password }}"`,
   which reads from Vault at deploy time. No real password, token, key
   or cloud account appears anywhere. `terraform.tfvars.example`
   contains dummy/local values only.
8. **Topology match:** image tags, ports and data directories in
   `main.tf` were cross-checked against `docker/docker-compose.yml`
   (Kafka apache/kafka:3.8.0 :9092, Pulsar apachepulsar/pulsar:3.3.2
   :6650/:8080, Redis redis:7.4 :6379) and against
   `docs/A4-security-notes.md` for the three gaps this phase closes.

## What was NOT run (must run on the laptop)

- `terraform fmt -check` — needs the Terraform binary.
- `terraform validate` — needs Terraform + the provider schemas.
- `terraform init` / `plan` / `apply` — needs Terraform + a running
  Minikube cluster. No `.terraform.lock.hcl` exists for this reason
  (see `terraform/LOCKFILE-NOTE.md`).
- `vault server`, `vault operator init/unseal`, `vault policy write`,
  `vault kv put` — needs the Vault binary and a running server.
- `setup-vault.sh`, `setup-kafka-scram.sh`, `setup-pulsar-jwt.sh`,
  `setup-redis-password.sh` — written and `bash -n` checked only; never
  executed against a real Vault.
- Vault Agent Injector install, `helm install` — no cluster here.
- Kafka `kafka-configs.sh` / `kafka-acls.sh` commands — printed by the
  script for the operator; never run.
- TLS certificate issuance for Kafka SASL_SSL / Pulsar — design only,
  no certificates exist in this repo.

## Known limitations of the manual HCL pass

A brace-balance + reference read is not a substitute for
`terraform validate`: it cannot catch a wrong argument name inside a
provider resource block (e.g. a misspelled field in
`kubernetes_deployment`), an invalid value type, or a provider-version
mismatch. Those are exactly what `terraform validate` on the laptop is
for — run it before `terraform plan`, and fix whatever it reports.
