# kafka.hcl — Vault policy for the Kafka SCRAM credential manager
# Least privilege: the operator script that creates/rotates Kafka SCRAM
# users (setup-kafka-scram.sh) may write ONLY the Kafka SCRAM secret path.
# It may not read Redis or Pulsar secrets and may not touch policies.
# The brokers themselves read this path via the app-read policy; the app
# never writes here.

path "secret/data/campus/kafka/scram" {
  capabilities = ["create", "read", "update", "delete"]
}

# Read the KV-v2 metadata (versions) so rotation can check the current
# version before writing a new one.
path "secret/metadata/campus/kafka/scram" {
  capabilities = ["read", "list"]
}
