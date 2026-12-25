# vault.hcl — HashiCorp Vault configuration, Phase 5, CYC386 SSD Lab Final
#
# LAB CONFIGURATION. Vault runs on the student's laptop only, listening on
# 127.0.0.1. Nothing here is reachable from another machine.
#
# Two ways to run it (see ../README.md):
#   DEV (lab demo):   vault server -dev -dev-root-token-id=<dummy>
#                     -dev ignores this file; it is for a quick demo only.
#   THIS FILE:        vault server -config=vault.hcl
#                     File storage, UI enabled, sealed at start — the
#                     operator must unseal with the keys from `vault operator init`.
#
# Start with:
#   vault server -config=vault.hcl
#   vault operator init -key-shares=5 -key-threshold=3   # ONCE, keys to a safe place
#   vault operator unseal   # x3, then: export VAULT_ADDR=http://127.0.0.1:8200

# Listener: localhost only. TLS is disabled here because the listener binds
# to 127.0.0.1 on a single laptop; a shared/network deployment MUST set
# tls_disable = 0 with a real certificate. Never bind Vault to 0.0.0.0.
listener "tcp" {
  address     = "127.0.0.1:8200"
  tls_disable = 1
}

# File storage: simple, local, good enough for the lab demo. A production
# deployment uses integrated Raft storage (storage "raft") or Consul.
storage "file" {
  path = "./vault-data"
}

# Web UI for the demo (http://127.0.0.1:8200/ui).
ui = true

# Disable mlock in the lab so Vault starts without extra privileges.
# (In production, leave mlock enabled so secrets are never swapped to disk.)
disable_mlock = true

# Log level for the demo; "info" keeps the audit-relevant lines readable.
log_level = "info"

api_addr = "http://127.0.0.1:8200"

# ---------------------------------------------------------------------------
# SEAL — DEV ONLY, COMMENTED OUT
# ---------------------------------------------------------------------------
# The seal stanza below is COMMENTED OUT on purpose: with no seal stanza,
# Vault uses Shamir's secret sharing (unseal keys from `vault operator init`),
# which is the correct behaviour for this lab — the operator holds the keys.
#
# An auto-unseal seal (AWS KMS, Azure Key Vault, GCP KMS, or Vault Transit)
# would let Vault restart without a human entering keys, but it needs a
# cloud KMS account and a real KMS key. This project has NO cloud account
# and NO KMS key, so auto-unseal is documented-as-design only. Do NOT
# uncomment this without a real KMS key — the example values are dummies.
#
# seal "awskms" {
#   region     = "us-east-1"          # DUMMY — no AWS account exists
#   kms_key_id = "arn:aws:kms:...:key/00000000-0000-0000-0000-000000000000"  # DUMMY
# }
#
# seal "transit" {
#   address            = "http://127.0.0.1:8200"  # DUMMY — needs a second Vault
#   token              = "s.DUMMY"                # DUMMY — never a real token
#   disable_renewal    = "false"
#   key_name           = "autounseal"             # DUMMY
#   mount_path         = "transit/"
#   tls_skip_verify    = "true"                   # DUMMY — never in production
# }
# ---------------------------------------------------------------------------
