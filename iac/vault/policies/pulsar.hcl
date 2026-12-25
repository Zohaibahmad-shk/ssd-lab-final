# pulsar.hcl — Vault policy for the Pulsar JWT credential manager
# Least privilege: the operator script that issues/rotates Pulsar JWTs
# (setup-pulsar-jwt.sh) may write ONLY the Pulsar JWT secret path.
# It may not read Redis or Kafka secrets and may not touch policies.

path "secret/data/campus/pulsar/jwt" {
  capabilities = ["create", "read", "update", "delete"]
}

# Read the KV-v2 metadata (versions) so rotation can check the current
# version before writing a new one.
path "secret/metadata/campus/pulsar/jwt" {
  capabilities = ["read", "list"]
}
