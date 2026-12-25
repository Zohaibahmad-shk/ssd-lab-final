#!/usr/bin/env bash
# setup-vault.sh — one-time Vault bootstrap for the Campus Event Monitoring System
# Phase 5, CYC386 SSD Lab Final. Run on the laptop AFTER Vault is unsealed.
#
#   export VAULT_ADDR=http://127.0.0.1:8200
#   vault login <root token from `vault operator init`>   # first run only
#   ./setup-vault.sh
#
# What it does:
#   1. Enables KV-v2 at secret/ (the secrets engine the app uses).
#   2. Writes the five policies in policies/ into Vault.
#   3. Enables Kubernetes auth and binds the role "campus-events-app" to
#      the ServiceAccount campus-events-app in namespace campus-events,
#      with the app-read policy and a 1h token TTL.
#   4. Enables file audit logging (audit.log next to this script).
#
# ALL secret values in this repo are DUMMY placeholders. Real values are
# generated on the laptop by the setup-*.sh scripts and never committed.
set -euo pipefail

VAULT_ADDR="${VAULT_ADDR:-http://127.0.0.1:8200}"
export VAULT_ADDR
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "== Vault bootstrap (VAULT_ADDR=$VAULT_ADDR) =="

# 0. Vault must be unsealed and reachable.
vault status >/dev/null || { echo "ERROR: Vault is not reachable or still sealed. Unseal it first (see ../README.md)."; exit 1; }

# 1. KV-v2 secrets engine at secret/ (idempotent: skip if already enabled).
if vault secrets list -format=json | grep -q '"secret/"'; then
  echo "secret/ already enabled, skipping."
else
  vault secrets enable -path=secret -version=2 kv
  echo "Enabled KV-v2 at secret/."
fi

# 2. Policies.
for policy in app-read admin kafka pulsar redis; do
  vault policy write "$policy" "$SCRIPT_DIR/policies/$policy.hcl"
  echo "Wrote policy: $policy"
done

# 3. Kubernetes auth (lets pods authenticate with their ServiceAccount).
if vault auth list -format=json | grep -q '"kubernetes/"'; then
  echo "kubernetes auth already enabled, skipping."
else
  vault auth enable kubernetes
  echo "Enabled kubernetes auth."
fi

# Minikube API address and CA — read from the laptop's kubeconfig.
KUBE_HOST="$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')"
KUBE_CA="$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}' | base64 -d > /tmp/campus-kube-ca.crt && echo /tmp/campus-kube-ca.crt)"
# Token reviewer JWT: the default SA token of the kube-system namespace.
REVIEWER_JWT="$(kubectl -n kube-system get secret "$(kubectl -n kube-system get serviceaccount default -o jsonpath='{.secrets[0].name}')" -o jsonpath='{.data.token}' | base64 -d)"

vault write auth/kubernetes/config \
  kubernetes_host="$KUBE_HOST" \
  kubernetes_ca_cert=@"$KUBE_CA" \
  token_reviewer_jwt="$REVIEWER_JWT"

vault write auth/kubernetes/role/campus-events-app \
  bound_service_account_names=campus-events-app \
  bound_service_account_namespaces=campus-events \
  policies=app-read \
  ttl=1h

echo "Wrote Kubernetes auth role: campus-events-app (policy app-read, ttl 1h)."

# 4. File audit log (so secret reads are recorded; see rotation-policy.md).
if vault audit list -format=json | grep -q '"file/"'; then
  echo "file audit device already enabled, skipping."
else
  vault audit enable file file_path="$SCRIPT_DIR/audit.log"
  echo "Enabled file audit logging -> $SCRIPT_DIR/audit.log"
fi

echo "== Vault bootstrap complete. Next: run setup-kafka-scram.sh, setup-pulsar-jwt.sh, setup-redis-password.sh =="
