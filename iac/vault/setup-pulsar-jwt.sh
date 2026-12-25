#!/usr/bin/env bash
# setup-pulsar-jwt.sh — create / rotate the Pulsar JWT credentials in Vault
# Phase 5, CYC386 SSD Lab Final. Run on the laptop after setup-vault.sh.
#
#   export VAULT_ADDR=http://127.0.0.1:8200
#   vault login <token with the pulsar policy>   # or the admin token
#   ./setup-pulsar-jwt.sh            # first setup
#   ./setup-pulsar-jwt.sh --rotate   # rotation (see rotation-policy.md)
#
# What it does:
#   1. Generates an RSA keypair for Pulsar token signing (on the laptop,
#      in a temp directory; the private key is NEVER stored in Vault or
#      committed — it stays on the laptop under ./pulsar-keys/, mode 600).
#   2. Issues a JWT for the admin role and one for the app role with the
#      Pulsar CLI, and stores the tokens + the PUBLIC key in Vault KV-v2
#      at secret/campus/pulsar/jwt. The broker reads the public key from
#      Vault (see terraform/main.tf) to verify tokens.
#
# DUMMY VALUES: the keypair and tokens below are generated fresh on the
# laptop at run time. The example subject/role names are placeholders.
# The private key file must be deleted after the demo if it is not needed
# for re-issuing tokens — see rotation-policy.md.
set -euo pipefail

VAULT_ADDR="${VAULT_ADDR:-http://127.0.0.1:8200}"
export VAULT_ADDR
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KEY_DIR="$SCRIPT_DIR/pulsar-keys"
mkdir -p "$KEY_DIR"
chmod 700 "$KEY_DIR"

if [[ "${1:-}" == "--rotate" ]]; then
  echo "ROTATION MODE: a fresh keypair and fresh tokens will be issued."
  echo "Old tokens stop working once the broker picks up the new public key — restart Pulsar, then re-issue client tokens."
fi

# 1. RSA keypair for token signing (private key stays on the laptop only).
if [[ ! -f "$KEY_DIR/pulsar-private.key" || "${1:-}" == "--rotate" ]]; then
  openssl genrsa -out "$KEY_DIR/pulsar-private.key" 2048
  openssl rsa -in "$KEY_DIR/pulsar-private.key" -pubout -out "$KEY_DIR/pulsar-public.key"
  chmod 600 "$KEY_DIR/pulsar-private.key" "$KEY_DIR/pulsar-public.key"
  echo "Generated RSA keypair in $KEY_DIR (private key mode 600, laptop only)."
else
  echo "Reusing existing keypair in $KEY_DIR."
fi

# 2. Issue tokens with the Pulsar CLI (needs the standalone broker's CLI;
#    adjust PULSAR_HOME if the CLI lives elsewhere on the laptop).
PULSAR_HOME="${PULSAR_HOME:-/opt/pulsar}"
if [[ -x "$PULSAR_HOME/bin/pulsar" ]]; then
  ADMIN_TOKEN="$("$PULSAR_HOME/bin/pulsar" tokens create \
    --private-key "file://$KEY_DIR/pulsar-private.key" \
    --subject admin --expiry-time 365d)"
  APP_TOKEN="$("$PULSAR_HOME/bin/pulsar" tokens create \
    --private-key "file://$KEY_DIR/pulsar-private.key" \
    --subject campus-events-app --expiry-time 90d)"
  echo "Issued admin token (365d) and app token (90d)."
else
  echo "WARNING: Pulsar CLI not found at $PULSAR_HOME/bin/pulsar."
  echo "Set PULSAR_HOME and re-run, or paste tokens by hand with:"
  echo "  vault kv put secret/campus/pulsar/jwt admin_token=<token> app_token=<token> public_key=@$KEY_DIR/pulsar-public.key"
  exit 1
fi

# 3. Store the tokens + PUBLIC key in Vault (private key never leaves the laptop).
vault kv put secret/campus/pulsar/jwt \
  admin_token="$ADMIN_TOKEN" \
  app_token="$APP_TOKEN" \
  public_key=@"$KEY_DIR/pulsar-public.key"

echo "Wrote secret/campus/pulsar/jwt (KV-v2). Broker verifies tokens with the stored public key."
echo "Private key remains at $KEY_DIR/pulsar-private.key — do not commit it."
