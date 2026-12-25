#!/usr/bin/env bash
# setup-redis-password.sh — set / rotate the Redis password in Vault
# Phase 5, CYC386 SSD Lab Final. Run on the laptop after setup-vault.sh.
#
#   export VAULT_ADDR=http://127.0.0.1:8200
#   vault login <token with the redis policy>   # or the admin token
#   ./setup-redis-password.sh            # first setup
#   ./setup-redis-password.sh --rotate   # rotation (see rotation-policy.md)
#
# What it does:
#   Writes the Redis password into Vault KV-v2 at secret/campus/redis.
#   The Vault Agent Injector delivers it to the Redis pod as the
#   "password" key of the campus-secrets Secret (see terraform/main.tf).
#   The old A4 flow (plain .env file, mode 600) is REPLACED by this:
#   no .env file is used for the Redis password any more.
#
# DUMMY VALUE: the default below is a placeholder (CHANGEME-...).
# On the laptop, pass a generated password or let the script generate one:
#   ./setup-redis-password.sh "$(openssl rand -base64 24)"
# The real password is never written to this file and never committed.
set -euo pipefail

VAULT_ADDR="${VAULT_ADDR:-http://127.0.0.1:8200}"
export VAULT_ADDR

ROTATE=false
NEW_PASSWORD="CHANGEME-redis-dummy-password"
for arg in "$@"; do
  case "$arg" in
    --rotate) ROTATE=true ;;
    *) NEW_PASSWORD="$arg" ;;
  esac
done

if [[ "$NEW_PASSWORD" == CHANGEME-* ]]; then
  echo "WARNING: using the DUMMY placeholder password. Generate a real one on the laptop:"
  echo "  ./setup-redis-password.sh \"\$(openssl rand -base64 24)\""
fi

if [[ "$ROTATE" == true ]]; then
  echo "ROTATION MODE: writing a new Redis password to Vault."
  echo "After this, restart the Redis pod AND every client pod so they pick up the new password (see rotation-policy.md)."
fi

vault kv put secret/campus/redis password="$NEW_PASSWORD"

echo "Wrote secret/campus/redis (KV-v2, key \"password\")."
echo "Verify with: vault kv get secret/campus/redis   (shows metadata only — use -field=password to print it)"
