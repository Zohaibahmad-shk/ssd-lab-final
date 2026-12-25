# Dockerfile - event-streaming workers (CYC386 SSD Lab Final, Phase 4)
#
# Multi-stage build for the Campus Event Monitoring System workers in
# src/event-streaming/ (kafka_producer / kafka_consumer / pulsar_producer /
# pulsar_consumer / monitor.py). One image, five entry points selected with
# the CMD (see docker-compose.override.yml and k8s/event-streaming-*.yaml).
#
# Hardening (CIS Docker Benchmark v1.7):
#   * pinned base image tag (python:3.12-slim, never :latest)
#   * pinned Python dependencies, --no-cache-dir, no pip cache left behind
#   * non-root user (appuser, uid 10001) - USER is set before CMD
#   * read-only root filesystem at run time (see compose override / k8s
#     securityContext); /tmp is a tmpfs, the app writes nothing to disk
#   * no secrets in the image: REDIS_PASSWORD is injected at run time only
#   * minimal layers, no build tools in the final image
#   * COPY (never ADD of a remote URL), .dockerignore keeps out .env etc.
#
# Build (from the repo root, on the student's WSL Ubuntu laptop):
#   docker build -f docker/event-streaming/Dockerfile -t campus-event-streaming:1.0 .
#
# NOTE: this image was NOT built or run on this machine (no Docker here).
# Static validation only - see reports/04-validation-log.txt.

# ---------- build stage ----------
FROM python:3.12-slim AS build
WORKDIR /build
COPY docker/event-streaming/requirements.txt ./
# Pinned versions (requirements.txt). --no-cache-dir keeps the layer small.
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# ---------- runtime stage ----------
FROM python:3.12-slim
LABEL org.opencontainers.image.title="campus-event-streaming" \
      org.opencontainers.image.description="Campus Event Monitoring System workers (Kafka/Pulsar/Redis)" \
      org.opencontainers.image.version="1.0" \
      maintainer="Zohaib Ahmad Tariq (FA23-BCT-054), Muhammad Naeem (FA23-BCT-027)"
RUN groupadd -r -g 10001 appgroup \
 && useradd -r -m -u 10001 -g appgroup appuser \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /install /usr/local
COPY src/event-streaming/events.py src/event-streaming/kafka_producer.py \
     src/event-streaming/kafka_consumer.py src/event-streaming/pulsar_producer.py \
     src/event-streaming/pulsar_consumer.py src/event-streaming/monitor.py ./
RUN chown -R appuser:appgroup /app \
 && chmod 0555 /app/*.py
USER appuser
# Endpoints default to the lab values; override with env at run time.
# (The scripts currently hard-code 127.0.0.1 for the brokers - see the
#  Phase 4 note in k8s/README.md. REDIS_PASSWORD is already env-driven.)
ENV PYTHONUNBUFFERED=1 \
    REDIS_HOST=redis \
    REDIS_PORT=6379 \
    KAFKA_BOOTSTRAP=kafka:9092 \
    PULSAR_SERVICE_URL=pulsar://pulsar:6650
# Default entry point: the Kafka consumer (long-running worker). The
# compose file and the k8s manifests override CMD per workload.
CMD ["python3", "kafka_consumer.py"]
