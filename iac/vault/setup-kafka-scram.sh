#!/usr/bin/env bash
# setup-kafka-scram.sh — create / rotate the Kafka SCRAM credentials in Vault
# Phase 5, CYC386 SSD Lab Final. Run on the laptop after setup-vault.sh.
#
#   export VAULT_ADDR=http://127.0.0.1:8200
#   vault login <token with the kafka policy>   # or the admin token
#   ./setup-kafka-scram.sh            # first setup
#   ./setup-kafka-scram.sh --rotate   # rotation (see rotation-policy.md)
#
# What it does:
#   1. Writes the broker SCRAM user + one SCRAM user per client (producer,
#      consumer) into Vault KV-v2 at secret/campus/kafka/scram.
#   2. Prints the kafka-configs.sh commands the operator runs against the
#      broker to create the matching SCRAM users + ACLs (one topic each).
#      Those commands are NOT run here: the broker must be up first, and
#      the operator runs them by hand so the credentials are never piped
#      through an unattended script.
#
# DUMMY VALUES: every password below is a placeholder (CHANGEME-...).
# On the laptop, replace them with generated values, e.g.
#   openssl rand -base64 24
# and never commit the real values.
set -euo pipefail

VAULT_ADDR="${VAULT_ADDR:-http://127.0.0.1:8200}"
export VAULT_ADDR

# --- DUMMY credentials (placeholders only — generate real ones on the laptop) ---
BROKER_USER="kafka-broker"
BROKER_PASS="CHANGEME-kafka-broker-dummy"
PRODUCER_USER="campus-producer"
PRODUCER_PASS="CHANGEME-campus-producer-dummy"
CONSUMER_USER="campus-consumer"
CONSUMER_PASS="CHANGEME-campus-consumer-dummy"

if [[ "${1:-}" == "--rotate" ]]; then
  echo "ROTATION MODE: new SCRAM passwords will be written to Vault."
  echo "After this, re-run the kafka-configs.sh commands below, then restart the broker."
fi

# 1. Store the credentials in Vault (KV-v2). The Vault Agent Injector
#    renders these into the Kafka pods as /vault/secrets/kafka-jaas.conf.
vault kv put secret/campus/kafka/scram \
  broker_username="$BROKER_USER" \
  broker_password="$BROKER_PASS" \
  producer_username="$PRODUCER_USER" \
  producer_password="$PRODUCER_PASS" \
  consumer_username="$CONSUMER_USER" \
  consumer_password="$CONSUMER_PASS"

echo "Wrote secret/campus/kafka/scram (KV-v2)."

# 2. Operator commands for the broker (run by hand once Kafka is up).
cat <<'EOF'

--- Run these against the broker (replace DUMMY passwords with the real ones) ---
# Create the SCRAM users (inter-broker + per-client):
kafka-configs.sh --bootstrap-server localhost:9092 \
  --alter --add-config 'SCRAM-SHA-512=[password=CHANGEME-kafka-broker-dummy]' \
  --entity-type users --entity-name kafka-broker
kafka-configs.sh --bootstrap-server localhost:9092 \
  --alter --add-config 'SCRAM-SHA-512=[password=CHANGEME-campus-producer-dummy]' \
  --entity-type users --entity-name campus-producer
kafka-configs.sh --bootstrap-server localhost:9092 \
  --alter --add-config 'SCRAM-SHA-512=[password=CHANGEME-campus-consumer-dummy]' \
  --entity-type users --entity-name campus-consumer

# ACLs — least privilege, one topic each (topics from terraform/variables.tf):
kafka-acls.sh --bootstrap-server localhost:9092 \
  --add --allow-principal User:campus-producer \
  --producer --topic campus-events
kafka-acls.sh --bootstrap-server localhost:9092 \
  --add --allow-principal User:campus-consumer \
  --consumer --topic campus-events --group campus-consumer-group
kafka-acls.sh --bootstrap-server localhost:9092 \
  --add --allow-principal User:campus-consumer \
  --consumer --topic campus-alerts --group campus-consumer-group

# Verify:
kafka-acls.sh --bootstrap-server localhost:9092 --list
EOF
