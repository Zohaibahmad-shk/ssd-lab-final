# redis.hcl — Vault policy for the Redis password manager
# Least privilege: the operator script that sets/rotates the Redis
# password (setup-redis-password.sh) may write ONLY the Redis secret path.
# It may not read Kafka or Pulsar secrets and may not touch policies.

path "secret/data/campus/redis" {
  capabilities = ["create", "read", "update", "delete"]
}

# Read the KV-v2 metadata (versions) so rotation can check the current
# version before writing a new one.
path "secret/metadata/campus/redis" {
  capabilities = ["read", "list"]
}
