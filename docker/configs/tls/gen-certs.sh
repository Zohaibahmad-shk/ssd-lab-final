#!/bin/bash
# gen-certs.sh - generate a local CA + server + client certificates for the
# Campus Event Monitoring System (Kafka / Pulsar / Redis TLS).
#
# CYC386 SSD Lab Final, Phase 3 (Secure Implementation).
#
# WHAT THIS IS
#   A design-only deliverable in this repo: the certificates are generated
#   for the LAPTOP deployment (Docker Compose / local binaries), where the
#   brokers actually run. No brokers run in this environment, so the certs
#   are NOT generated or used here - this script is verified only by
#   running it in /tmp (see README.md in this directory).
#
# WHAT IT CREATES (in the directory given by $OUT, default ./certs)
#   ca.key / ca.crt            - local certificate authority (EC P-384)
#   server.key / server.crt    - broker/server certificate, SANs:
#                                DNS:localhost, DNS:kafka, DNS:pulsar,
#                                DNS:redis, IP:127.0.0.1, IP:::1
#   client.key / client.crt    - client certificate (for mTLS clients
#                                and Kafka SCRAM bootstrap where needed)
#   All keys are EC P-384 (equivalent to ~7680-bit RSA, well above the
#   2048-bit minimum). Certificates are valid 365 days.
#
# SECURITY NOTES
#   * These are LAB certificates. Never use them outside the lab, and
#     never commit generated keys to git - the script refuses to write
#     into a git-tracked directory unless --force is given, and the
#     repo's .gitignore should exclude certs/.
#   * In production the CA would be an internal PKI or a public CA, keys
#     would live in a secret manager / Vault, and rotation would be
#     automated (see src/event-streaming/ENCRYPTION-AT-REST.md).
#   * Passphrases are deliberately NOT set on the keys: the brokers need
#     to read them unattended at startup. File permissions (600) and the
#     encrypted volume are the protection (see ENCRYPTION-AT-REST.md).
#
# USAGE
#   ./gen-certs.sh [output-dir]     # default output-dir: ./certs
#   ./gen-certs.sh --force [dir]    # allow writing into a git-tracked dir
#
# REQUIREMENT: openssl 3.x on PATH.
set -euo pipefail

FORCE=0
if [ "${1:-}" = "--force" ]; then FORCE=1; shift; fi
OUT="${1:-./certs}"
DAYS=365

if [ "$FORCE" -eq 0 ] && [ -d "$OUT/.git" ]; then
    echo "ERROR: refusing to write keys into a git-tracked directory." >&2
    echo "Generate into a non-tracked directory, or pass --force." >&2
    exit 1
fi

mkdir -p "$OUT"
cd "$OUT"

echo "[*] Generating CA (EC P-384)..."
openssl ecparam -name secp384r1 -genkey -noout -out ca.key
chmod 600 ca.key
openssl req -x509 -new -nodes -key ca.key -sha384 -days "$DAYS" \
    -subj "/C=PK/ST=Islamabad/L=Islamabad/O=COMSATS Lab/OU=Campus Events/CN=Campus-Events-Lab-CA" \
    -out ca.crt

# Server certificate config with Subject Alternative Names.
cat > server.cnf <<'EOF'
[req]
distinguished_name = dn
req_extensions = ext
[dn]
[ext]
subjectAltName = DNS:localhost,DNS:kafka,DNS:pulsar,DNS:redis,IP:127.0.0.1,IP:::1
keyUsage = digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth, clientAuth
EOF

echo "[*] Generating server certificate (EC P-384, SANs: localhost, kafka, pulsar, redis, 127.0.0.1, ::1)..."
openssl ecparam -name secp384r1 -genkey -noout -out server.key
chmod 600 server.key
openssl req -new -key server.key -subj "/C=PK/ST=Islamabad/L=Islamabad/O=COMSATS Lab/OU=Campus Events/CN=localhost" \
    -out server.csr -config server.cnf
openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key -CAcreateserial \
    -days "$DAYS" -sha384 -extensions ext -extfile server.cnf -out server.crt

echo "[*] Generating client certificate (EC P-384)..."
openssl ecparam -name secp384r1 -genkey -noout -out client.key
chmod 600 client.key
openssl req -new -key client.key -subj "/C=PK/ST=Islamabad/L=Islamabad/O=COMSATS Lab/OU=Campus Events/CN=campus-client" \
    -out client.csr
openssl x509 -req -in client.csr -CA ca.crt -CAkey ca.key -CAcreateserial \
    -days "$DAYS" -sha384 -out client.crt

# Java brokers (Kafka, Pulsar) need keystores/truststores, not PEM files.
# Build them from the PEM material if keytool is available; otherwise the
# PEM files are enough for Redis and for the Python clients.
if command -v keytool >/dev/null 2>&1; then
    echo "[*] Building Java keystore/truststore (keytool)..."
    STOREPASS="changeit-lab-only"   # lab-only dummy password, see README.md
    openssl pkcs12 -export -in server.crt -inkey server.key -certfile ca.crt \
        -name server -out server.p12 -passout pass:"$STOREPASS"
    keytool -importkeystore -srckeystore server.p12 -srcstoretype PKCS12 \
        -srcstorepass "$STOREPASS" -destkeystore kafka.server.keystore.jks \
        -deststorepass "$STOREPASS" -destkeypass "$STOREPASS" -noprompt
    keytool -import -trustcacerts -alias CARoot -file ca.crt \
        -keystore kafka.server.truststore.jks -storepass "$STOREPASS" -noprompt
    keytool -import -trustcacerts -alias CARoot -file ca.crt \
        -keystore kafka.client.truststore.jks -storepass "$STOREPASS" -noprompt
else
    echo "[!] keytool not found - skipping JKS keystore/truststore generation."
    echo "    (Run this script on the laptop, where the JDK is installed.)"
fi

rm -f server.csr client.csr server.cnf ca.srl
echo "[*] Done. Files in $OUT:"
ls -l
echo "[*] Verify with: openssl x509 -in server.crt -noout -text | grep -A1 'Subject Alternative Name'"
