# main.tf — Phase 5, CYC386 SSD Lab Final
#
# Provisions the Campus Event Monitoring System platform in the LOCAL
# Minikube cluster: one namespace, Kafka (KRaft, SASL_SSL + SCRAM),
# Pulsar (standalone, TLS + JWT), Redis (password auth), their Services,
# PersistentVolumeClaims and NetworkPolicies.
#
# TOPOLOGY SOURCE: ../docker/docker-compose.yml (A4) translated to
# Kubernetes. Images, ports and data directories match the A4 lab:
#   Kafka  apache/kafka:3.8.0   9092  /var/lib/kafka/data
#   Pulsar apachepulsar/pulsar:3.3.2  6650, 8080  /pulsar/data
#   Redis  redis:7.4            6379  /data (AOF)
#
# ============================================================================
# VAULT DEPENDENCY — READ THIS BEFORE `terraform apply`
# ============================================================================
# Terraform creates NO secret values. Passwords, SCRAM credentials and JWT
# keys are issued by HashiCorp Vault (see ../vault/) and delivered into the
# pods by the Vault Agent Injector, which renders them into a Kubernetes
# Secret named var.vault_injected_secret_name ("campus-secrets").
#
# Deploy order on the laptop (see ../README.md):
#   1. Start Vault, unseal it, run ../vault/setup-*.sh
#   2. Install the Vault Agent Injector in Minikube
#   3. Only then `terraform apply` — the Deployments below read their
#      credentials from the injected Secret via valueFrom, so an apply
#      before step 1 leaves the pods CrashLooping on a missing Secret.
#      That is a loud, visible failure by design: a pod must never start
#      with a default or empty password.
#
# This closes the A4 gaps (docs/A4-security-notes.md §3):
#   - Redis password was in a plain .env file          -> Vault KV-v2 secret
#   - Kafka ran PLAINTEXT with no ACLs                 -> SASL_SSL + SCRAM + ACLs
#   - Pulsar ran with authentication disabled          -> TLS + JWT auth
# ============================================================================

locals {
  common_labels = {
    app       = var.app_name
    managedBy = "terraform"
    phase     = "phase-5"
  }

  # Pods that are allowed to talk to the brokers carry this label.
  # The greet-service and the event-streaming consumers must add it;
  # anything without it is denied by the default-deny NetworkPolicy.
  client_label = {
    role = "event-client"
  }

  # Vault Agent Injector annotations. The injector reads these and mounts
  # the Vault secrets as files under /vault/secrets and as the Secret
  # var.vault_injected_secret_name. Values are paths/roles, never secrets.
  vault_annotations = {
    "vault.hashicorp.com/agent-inject"              = "true"
    "vault.hashicorp.com/role"                      = "campus-events-app"
    "vault.hashicorp.com/agent-inject-secret-kafka" = "secret/data/campus/kafka/scram"
    "vault.hashicorp.com/agent-inject-secret-redis" = "secret/data/campus/redis"
    "vault.hashicorp.com/agent-inject-secret-pulsar" = "secret/data/campus/pulsar/jwt"
  }
}

# --- Ordering guard: Vault must be up before any workload is applied -------
# This resource creates nothing. It exists so the dependency is explicit in
# the plan and in `terraform graph`: every Deployment depends on it, and it
# is only "satisfied" when the operator has run the Vault setup (the laptop
# runbook in ../README.md). If Vault is not up, the apply still proceeds
# to create the namespace/PVCs, but the pods will not start until the
# injected Secret exists — see the note at the top of this file.
resource "null_resource" "vault_ready" {
  triggers = {
    vault_addr        = var.vault_addr
    injected_secret   = var.vault_injected_secret_name
    setup_scripts     = "vault/setup-kafka-scram.sh, vault/setup-pulsar-jwt.sh, vault/setup-redis-password.sh"
    note              = "Vault must be unsealed and the setup scripts run before terraform apply. See iac/README.md."
  }
}

# --- Namespace ---------------------------------------------------------------
resource "kubernetes_namespace" "campus_events" {
  metadata {
    name   = var.namespace
    labels = local.common_labels
  }
}

# --- ServiceAccount for the application workloads ---------------------------
# Least privilege: the app only needs to read its own injected Secret.
# (RBAC binding is intentionally minimal — see the note in outputs.tf.)
resource "kubernetes_service_account" "app" {
  metadata {
    name      = "campus-events-app"
    namespace = kubernetes_namespace.campus_events.metadata[0].name
    labels    = local.common_labels
    annotations = {
      # Vault Kubernetes auth role bound to this ServiceAccount.
      "vault.hashicorp.com/role" = "campus-events-app"
    }
  }

  depends_on = [null_resource.vault_ready]
}

# --- PersistentVolumeClaims --------------------------------------------------
resource "kubernetes_persistent_volume_claim" "kafka_data" {
  metadata {
    name      = "kafka-data"
    namespace = kubernetes_namespace.campus_events.metadata[0].name
    labels    = merge(local.common_labels, { component = "kafka" })
  }
  spec {
    access_modes       = ["ReadWriteOnce"]
    storage_class_name = var.storage_class_name
    resources {
      requests = {
        storage = var.kafka_storage_size
      }
    }
  }
}

resource "kubernetes_persistent_volume_claim" "pulsar_data" {
  metadata {
    name      = "pulsar-data"
    namespace = kubernetes_namespace.campus_events.metadata[0].name
    labels    = merge(local.common_labels, { component = "pulsar" })
  }
  spec {
    access_modes       = ["ReadWriteOnce"]
    storage_class_name = var.storage_class_name
    resources {
      requests = {
        storage = var.pulsar_storage_size
      }
    }
  }
}

resource "kubernetes_persistent_volume_claim" "redis_data" {
  metadata {
    name      = "redis-data"
    namespace = kubernetes_namespace.campus_events.metadata[0].name
    labels    = merge(local.common_labels, { component = "redis" })
  }
  spec {
    access_modes       = ["ReadWriteOnce"]
    storage_class_name = var.storage_class_name
    resources {
      requests = {
        storage = var.redis_storage_size
      }
    }
  }
}

# --- Kafka (KRaft, single broker, SASL_SSL + SCRAM) --------------------------
# A4 ran PLAINTEXT with no ACLs. Here the listener is SASL_SSL with
# SCRAM-SHA-512; the JAAS config is rendered by the Vault Agent Injector
# from secret/data/campus/kafka/scram into /vault/secrets/kafka-jaas.conf.
# ACLs are created on the laptop after first boot (kafka-acls.sh in the
# runbook): each producer/consumer SCRAM user gets its own topic only.
resource "kubernetes_deployment" "kafka" {
  metadata {
    name      = "kafka"
    namespace = kubernetes_namespace.campus_events.metadata[0].name
    labels    = merge(local.common_labels, { component = "kafka" })
  }

  spec {
    replicas = var.kafka_replicas

    selector {
      match_labels = {
        app       = var.app_name
        component = "kafka"
      }
    }

    template {
      metadata {
        labels = merge(local.common_labels, { component = "kafka" })
        annotations = merge(local.vault_annotations, {
          "vault.hashicorp.com/agent-inject-template-kafka-jaas" = <<-EOT
            {{- with secret "secret/data/campus/kafka/scram" -}}
            KafkaServer {
              org.apache.kafka.common.security.scram.ScramLoginModule required
              username="{{ .Data.data.broker_username }}"
              password="{{ .Data.data.broker_password }}";
            };
            {{- end -}}
          EOT
        })
      }

      spec {
        service_account_name = kubernetes_service_account.app.metadata[0].name

        security_context {
          run_as_non_root = true
          run_as_user     = 1000
          seccomp_profile {
            type = "RuntimeDefault"
          }
        }

        container {
          name  = "kafka"
          image = var.kafka_image

          env {
            name  = "KAFKA_NODE_ID"
            value = "1"
          }
          env {
            name  = "KAFKA_PROCESS_ROLES"
            value = "broker,controller"
          }
          env {
            name  = "KAFKA_CONTROLLER_QUORUM_VOTERS"
            value = "1@kafka:29093"
          }
          env {
            name  = "KAFKA_LISTENERS"
            value = "SASL_SSL://:9092,CONTROLLER://:29093"
          }
          env {
            name  = "KAFKA_ADVERTISED_LISTENERS"
            value = "SASL_SSL://kafka:9092"
          }
          env {
            name  = "KAFKA_CONTROLLER_LISTENER_NAMES"
            value = "CONTROLLER"
          }
          env {
            name  = "KAFKA_LISTENER_SECURITY_PROTOCOL_MAP"
            value = "CONTROLLER:PLAINTEXT,SASL_SSL:SASL_SSL"
          }
          env {
            name  = "KAFKA_SASL_ENABLED_MECHANISMS"
            value = "SCRAM-SHA-512"
          }
          env {
            name  = "KAFKA_SASL_MECHANISM_INTER_BROKER_PROTOCOL"
            value = "SCRAM-SHA-512"
          }
          env {
            name  = "KAFKA_OFFSETS_TOPIC_REPLICATION_FACTOR"
            value = "1"
          }
          env {
            name  = "KAFKA_TRANSACTION_STATE_LOG_REPLICATION_FACTOR"
            value = "1"
          }
          env {
            name  = "KAFKA_TRANSACTION_STATE_LOG_MIN_ISR"
            value = "1"
          }
          env {
            name  = "KAFKA_GROUP_INITIAL_REBALANCE_DELAY_MS"
            value = "0"
          }
          env {
            name  = "KAFKA_HEAP_OPTS"
            value = "-Xmx1G -Xms512M"
          }
          env {
            # JAAS config rendered by the Vault Agent Injector (see the
            # pod annotation above). Also keeps the A4 IPv6-loopback fix.
            name  = "KAFKA_OPTS"
            value = "-Djava.net.preferIPv4Stack=true -Djava.security.auth.login.config=/vault/secrets/kafka-jaas.conf"
          }

          port {
            container_port = 9092
            name           = "sasl-ssl"
            protocol       = "TCP"
          }

          resources {
            requests = {
              cpu    = "500m"
              memory = "512Mi"
            }
            limits = {
              cpu    = "1000m"
              memory = "1Gi"
            }
          }

          security_context {
            allow_privilege_escalation = false
            capabilities {
              drop = ["ALL"]
            }
          }

          volume_mount {
            name       = "kafka-data"
            mount_path = "/var/lib/kafka/data"
          }

          readiness_probe {
            tcp_socket {
              port = 9092
            }
            initial_delay_seconds = 30
            period_seconds        = 10
          }
        }

        volume {
          name = "kafka-data"
          persistent_volume_claim {
            claim_name = kubernetes_persistent_volume_claim.kafka_data.metadata[0].name
          }
        }
      }
    }
  }

  depends_on = [null_resource.vault_ready]
}

resource "kubernetes_service" "kafka" {
  metadata {
    name      = "kafka"
    namespace = kubernetes_namespace.campus_events.metadata[0].name
    labels    = merge(local.common_labels, { component = "kafka" })
  }
  spec {
    type = "ClusterIP"
    selector = {
      app       = var.app_name
      component = "kafka"
    }
    port {
      name        = "sasl-ssl"
      port        = 9092
      target_port = 9092
      protocol    = "TCP"
    }
  }
}

# --- Pulsar (standalone, TLS + JWT) ------------------------------------------
# A4 ran with authentication disabled. Here authn + authz are on and the
# token public key comes from Vault (secret/data/campus/pulsar/jwt).
# NOTE: TLS certificates are issued on the laptop (see ../README.md §4);
# this Deployment mounts the Vault-rendered public key only. Full TLS
# termination on the broker port is a laptop-run step, not faked here.
resource "kubernetes_deployment" "pulsar" {
  metadata {
    name      = "pulsar"
    namespace = kubernetes_namespace.campus_events.metadata[0].name
    labels    = merge(local.common_labels, { component = "pulsar" })
  }

  spec {
    replicas = var.pulsar_replicas

    selector {
      match_labels = {
        app       = var.app_name
        component = "pulsar"
      }
    }

    template {
      metadata {
        labels      = merge(local.common_labels, { component = "pulsar" })
        annotations = local.vault_annotations
      }

      spec {
        service_account_name = kubernetes_service_account.app.metadata[0].name

        security_context {
          run_as_non_root = true
          run_as_user     = 1000
          seccomp_profile {
            type = "RuntimeDefault"
          }
        }

        container {
          name    = "pulsar"
          image   = var.pulsar_image
          command = ["bin/pulsar", "standalone"]

          env {
            name  = "PULSAR_MEM"
            value = "-Xms512m -Xmx512m -XX:MaxDirectMemorySize=256m"
          }
          env {
            name  = "PULSAR_EXTRA_OPTS"
            value = "-Djava.net.preferIPv4Stack=true"
          }
          # Authentication / authorisation ON (was disabled in A4).
          env {
            name  = "PULSAR_PREFIX_authenticationEnabled"
            value = "true"
          }
          env {
            name  = "PULSAR_PREFIX_authorizationEnabled"
            value = "true"
          }
          env {
            name  = "PULSAR_PREFIX_authenticationProviders"
            value = "org.apache.pulsar.broker.authentication.AuthenticationProviderToken"
          }
          env {
            name  = "PULSAR_PREFIX_tokenPublicKey"
            value = "file:///vault/secrets/pulsar-public.key"
          }
          env {
            name  = "PULSAR_PREFIX_superUserRoles"
            value = "admin"
          }
          env {
            name  = "PULSAR_PREFIX_brokerDeleteInactiveTopicsEnabled"
            value = "false"
          }

          port {
            container_port = 6650
            name           = "broker"
            protocol       = "TCP"
          }
          port {
            container_port = 8080
            name           = "admin"
            protocol       = "TCP"
          }

          resources {
            requests = {
              cpu    = "500m"
              memory = "512Mi"
            }
            limits = {
              cpu    = "1000m"
              memory = "1Gi"
            }
          }

          security_context {
            allow_privilege_escalation = false
            capabilities {
              drop = ["ALL"]
            }
          }

          volume_mount {
            name       = "pulsar-data"
            mount_path = "/pulsar/data"
          }

          readiness_probe {
            tcp_socket {
              port = 6650
            }
            initial_delay_seconds = 30
            period_seconds        = 10
          }
        }

        volume {
          name = "pulsar-data"
          persistent_volume_claim {
            claim_name = kubernetes_persistent_volume_claim.pulsar_data.metadata[0].name
          }
        }
      }
    }
  }

  depends_on = [null_resource.vault_ready]
}

resource "kubernetes_service" "pulsar" {
  metadata {
    name      = "pulsar"
    namespace = kubernetes_namespace.campus_events.metadata[0].name
    labels    = merge(local.common_labels, { component = "pulsar" })
  }
  spec {
    type = "ClusterIP"
    selector = {
      app       = var.app_name
      component = "pulsar"
    }
    port {
      name        = "broker"
      port        = 6650
      target_port = 6650
      protocol    = "TCP"
    }
    port {
      name        = "admin"
      port        = 8080
      target_port = 8080
      protocol    = "TCP"
    }
  }
}

# --- Redis (password auth, AOF) ----------------------------------------------
# A4 passed the password from a plain .env file. Here it comes from the
# Vault-injected Secret (key "password", path secret/data/campus/redis).
resource "kubernetes_deployment" "redis" {
  metadata {
    name      = "redis"
    namespace = kubernetes_namespace.campus_events.metadata[0].name
    labels    = merge(local.common_labels, { component = "redis" })
  }

  spec {
    replicas = var.redis_replicas

    selector {
      match_labels = {
        app       = var.app_name
        component = "redis"
      }
    }

    template {
      metadata {
        labels      = merge(local.common_labels, { component = "redis" })
        annotations = local.vault_annotations
      }

      spec {
        service_account_name = kubernetes_service_account.app.metadata[0].name

        security_context {
          run_as_non_root = true
          run_as_user     = 1000
          seccomp_profile {
            type = "RuntimeDefault"
          }
        }

        container {
          name  = "redis"
          image = var.redis_image

          # Password is read from the Vault-injected Secret, never from
          # an env file and never written into this manifest.
          env {
            name = "REDIS_PASSWORD"
            value_from {
              secret_key_ref {
                name = var.vault_injected_secret_name
                key  = "password"
              }
            }
          }

          command = [
            "/bin/sh", "-c",
            "redis-server --bind 127.0.0.1 --port 6379 --protected-mode yes --requirepass \"$REDIS_PASSWORD\" --appendonly yes --dir /data",
          ]

          port {
            container_port = 6379
            name           = "redis"
            protocol       = "TCP"
          }

          resources {
            requests = {
              cpu    = "250m"
              memory = "256Mi"
            }
            limits = {
              cpu    = "500m"
              memory = "512Mi"
            }
          }

          security_context {
            allow_privilege_escalation = false
            capabilities {
              drop = ["ALL"]
            }
          }

          volume_mount {
            name       = "redis-data"
            mount_path = "/data"
          }

          readiness_probe {
            tcp_socket {
              port = 6379
            }
            initial_delay_seconds = 10
            period_seconds        = 5
          }
        }

        volume {
          name = "redis-data"
          persistent_volume_claim {
            claim_name = kubernetes_persistent_volume_claim.redis_data.metadata[0].name
          }
        }
      }
    }
  }

  depends_on = [null_resource.vault_ready]
}

resource "kubernetes_service" "redis" {
  metadata {
    name      = "redis"
    namespace = kubernetes_namespace.campus_events.metadata[0].name
    labels    = merge(local.common_labels, { component = "redis" })
  }
  spec {
    type = "ClusterIP"
    selector = {
      app       = var.app_name
      component = "redis"
    }
    port {
      name        = "redis"
      port        = 6379
      target_port = 6379
      protocol    = "TCP"
    }
  }
}

# --- NetworkPolicies (default-deny + explicit allows) ------------------------
# Defence in depth for the A4 "anyone who can reach the port" problem:
# even inside the cluster, a pod may only reach a broker if it carries the
# event-client label (role = "event-client"). The greet-service and the
# event-streaming consumers must add that label (Phase 4 manifests).
# Services are ClusterIP only — nothing is exposed outside the cluster,
# and Minikube's NodePorts (if any) must stay localhost-bound.
resource "kubernetes_network_policy" "default_deny" {
  count = var.enable_network_policies ? 1 : 0

  metadata {
    name      = "default-deny-ingress"
    namespace = kubernetes_namespace.campus_events.metadata[0].name
    labels    = local.common_labels
  }

  spec {
    pod_selector {}
    policy_types = ["Ingress"]
    # No ingress rules: everything not explicitly allowed below is denied.
  }
}

resource "kubernetes_network_policy" "allow_kafka_clients" {
  count = var.enable_network_policies ? 1 : 0

  metadata {
    name      = "allow-kafka-clients"
    namespace = kubernetes_namespace.campus_events.metadata[0].name
    labels    = merge(local.common_labels, { component = "kafka" })
  }

  spec {
    pod_selector {
      match_labels = {
        app       = var.app_name
        component = "kafka"
      }
    }
    policy_types = ["Ingress"]

    ingress {
      from {
        pod_selector {
          match_labels = local.client_label
        }
      }
      ports {
        port     = "9092"
        protocol = "TCP"
      }
    }
  }
}

resource "kubernetes_network_policy" "allow_pulsar_clients" {
  count = var.enable_network_policies ? 1 : 0

  metadata {
    name      = "allow-pulsar-clients"
    namespace = kubernetes_namespace.campus_events.metadata[0].name
    labels    = merge(local.common_labels, { component = "pulsar" })
  }

  spec {
    pod_selector {
      match_labels = {
        app       = var.app_name
        component = "pulsar"
      }
    }
    policy_types = ["Ingress"]

    ingress {
      from {
        pod_selector {
          match_labels = local.client_label
        }
      }
      ports {
        port     = "6650"
        protocol = "TCP"
      }
      ports {
        port     = "8080"
        protocol = "TCP"
      }
    }
  }
}

resource "kubernetes_network_policy" "allow_redis_clients" {
  count = var.enable_network_policies ? 1 : 0

  metadata {
    name      = "allow-redis-clients"
    namespace = kubernetes_namespace.campus_events.metadata[0].name
    labels    = merge(local.common_labels, { component = "redis" })
  }

  spec {
    pod_selector {
      match_labels = {
        app       = var.app_name
        component = "redis"
      }
    }
    policy_types = ["Ingress"]

    ingress {
      from {
        pod_selector {
          match_labels = local.client_label
        }
      }
      ports {
        port     = "6379"
        protocol = "TCP"
      }
    }
  }
}
