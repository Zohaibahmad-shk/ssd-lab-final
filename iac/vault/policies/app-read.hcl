# app-read.hcl — Vault policy for the Campus Events application
# Least privilege: the app may READ the three service secrets it needs and
# renew its own token. It may NOT write, delete, list other paths, or read
# the admin or broker credentials.
#
# Bound to: Kubernetes ServiceAccount campus-events-app via the Vault
# Kubernetes auth role "campus-events-app" (see setup-vault.sh).

# Read the Redis password (key "password").
path "secret/data/campus/redis" {
  capabilities = ["read"]
}

# Read the Kafka SCRAM credentials (keys broker_username, broker_password,
# and per-client users created by setup-kafka-scram.sh).
path "secret/data/campus/kafka/scram" {
  capabilities = ["read"]
}

# Read the Pulsar JWT (keys token, public_key).
path "secret/data/campus/pulsar/jwt" {
  capabilities = ["read"]
}

# Read the app's own non-secret config (e.g. topic names, endpoints).
path "secret/data/campus/app" {
  capabilities = ["read"]
}

# Renew / revoke only its own token.
path "auth/token/renew-self" {
  capabilities = ["update"]
}
path "auth/token/revoke-self" {
  capabilities = ["update"]
}
