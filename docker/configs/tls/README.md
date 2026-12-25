# TLS configs — Campus Event Monitoring System (Phase 3)

**Status: DESIGN-ONLY.** The files in this directory are configuration
text and a certificate-generation script. They were written in this
environment but **not run against live brokers** — no Kafka, Pulsar or
Redis binary runs here, so nothing in this directory has been applied
to or tested against a live broker. They are applied on the laptop
deployment, where the brokers actually run.

## Files

| File | What it is |
| --- | --- |
| `gen-certs.sh` | Generates a local CA + server + client certificates with `openssl` (EC P-384 keys, 365-day validity, SANs: `localhost`, `kafka`, `pulsar`, `redis`, `127.0.0.1`, `::1`). Also builds Java JKS keystore/truststore files with `keytool` when available. |
| `server.properties.tls-additions` | Kafka: SASL_SSL listener, SCRAM-SHA-256, TLS 1.3 only, mTLS (`ssl.client.auth=required`), ACL authoriser, deny-by-default, plus the `kafka-configs.sh` / `kafka-acls.sh` commands to create users and ACLs. |
| `broker.conf.tls-additions` | Pulsar: TLS ports 6651/8443, TLS 1.3 only, JWT authentication (`AuthenticationProviderToken`), authorisation enabled, per-role grants. |
| `redis.conf.tls-additions` | Redis: `tls-port 6379` with plaintext port disabled (`port 0`), TLS 1.3 only, mTLS (`tls-auth-clients yes`), plus the `redis-py` `ssl=True` client settings. |

## Applying on the laptop

```bash
cd docker/configs/tls
./gen-certs.sh /path/to/certs        # creates ca/server/client PEM + JKS
# Kafka:   append server.properties.tls-additions to server.properties
# Pulsar:  append broker.conf.tls-additions to broker.conf
# Redis:   append redis.conf.tls-additions to redis.conf
# Then create the SCRAM users / JWT keys / ACLs as noted in each file,
# and restart the three services.
```

## Verification of the script (done here)

`gen-certs.sh` was executed in `/tmp` (not in the repo) to prove it
runs end to end with the OpenSSL available here (3.0.13): CA, server
and client certificates were created (EC P-384 keys), the server
certificate carries the documented SANs
(`DNS:localhost, DNS:kafka, DNS:pulsar, DNS:redis, IP:127.0.0.1,
IP:::1`), both certificates verify against the CA (`openssl verify`
→ `OK`), and `keytool` was present so the JKS keystore/truststore
files (`kafka.server.keystore.jks`, `kafka.server.truststore.jks`,
`kafka.client.truststore.jks`) were also created. The generated `/tmp`
certificates and keys were deleted after verification; **no generated
keys are committed to this repo**.

## Secrets in this directory

None. The only password-like string is the lab-only dummy keystore
password `changeit-lab-only` in `gen-certs.sh`, labelled as such; the
real keystore/truststore passwords must come from the secret manager
on the laptop. Real secrets (Kafka SCRAM passwords, Pulsar JWT private
key, Redis password) are never written in these files.
