# variables.tf — Phase 5, CYC386 SSD Lab Final
#
# Every variable has a description, a type, a safe default and, where it
# matters, a validation block. All defaults are dummy / lab-local values.
# Nothing here is a real credential: secret VALUES come from Vault at
# deploy time (see ../vault/ and the Vault-dependency note in main.tf).

variable "kubeconfig_path" {
  description = "Path to the kubeconfig file Minikube writes on the laptop."
  type        = string
  default     = "~/.kube/config"
}

variable "kube_context" {
  description = "kubectl context Terraform must use. Must be the local Minikube context, never a cloud cluster."
  type        = string
  default     = "minikube"

  validation {
    condition     = var.kube_context == "minikube"
    error_message = "This project is local-only. kube_context must be \"minikube\"."
  }
}

variable "namespace" {
  description = "Kubernetes namespace for the Campus Event Monitoring System."
  type        = string
  default     = "campus-events"

  validation {
    condition     = can(regex("^[a-z0-9]([-a-z0-9]*[a-z0-9])?$", var.namespace)) && length(var.namespace) <= 63
    error_message = "namespace must be a valid DNS-1123 label (lowercase letters, digits, hyphens; max 63 chars)."
  }
}

variable "app_name" {
  description = "Label prefix applied to every resource Terraform creates."
  type        = string
  default     = "campus-events"
}

# --- Kafka (KRaft, single broker in the lab) -------------------------------
variable "kafka_image" {
  description = "Kafka container image. Must be pinned to a version, never :latest."
  type        = string
  default     = "apache/kafka:3.8.0"

  validation {
    condition     = !endswith(var.kafka_image, ":latest")
    error_message = "Kafka image must be pinned to a version tag, not :latest."
  }
}

variable "kafka_replicas" {
  description = "Kafka broker replicas. 1 in the lab (single node, no replication — A4 security-notes §3). 3 in a real deployment."
  type        = number
  default     = 1

  validation {
    condition     = var.kafka_replicas >= 1 && var.kafka_replicas <= 3
    error_message = "kafka_replicas must be between 1 and 3."
  }
}

variable "kafka_storage_size" {
  description = "Persistent storage for the Kafka log directory."
  type        = string
  default     = "5Gi"
}

variable "kafka_topics" {
  description = "Topics the platform creates. Producers/consumers get ACLs for their own topic only (see ../vault/policies/kafka.hcl)."
  type        = list(string)
  default     = ["campus-events", "campus-alerts"]
}

# --- Pulsar (standalone in the lab) -----------------------------------------
variable "pulsar_image" {
  description = "Pulsar container image. Must be pinned to a version, never :latest."
  type        = string
  default     = "apachepulsar/pulsar:3.3.2"

  validation {
    condition     = !endswith(var.pulsar_image, ":latest")
    error_message = "Pulsar image must be pinned to a version tag, not :latest."
  }
}

variable "pulsar_replicas" {
  description = "Pulsar broker replicas. 1 (standalone) in the lab."
  type        = number
  default     = 1

  validation {
    condition     = var.pulsar_replicas >= 1 && var.pulsar_replicas <= 3
    error_message = "pulsar_replicas must be between 1 and 3."
  }
}

variable "pulsar_storage_size" {
  description = "Persistent storage for the Pulsar standalone data directory."
  type        = string
  default     = "5Gi"
}

# --- Redis -------------------------------------------------------------------
variable "redis_image" {
  description = "Redis container image. Must be pinned to a version, never :latest."
  type        = string
  default     = "redis:7.4"

  validation {
    condition     = !endswith(var.redis_image, ":latest")
    error_message = "Redis image must be pinned to a version tag, not :latest."
  }
}

variable "redis_replicas" {
  description = "Redis replicas. 1 in the lab (AOF persistence, no replication — A4 security-notes §3)."
  type        = number
  default     = 1

  validation {
    condition     = var.redis_replicas >= 1 && var.redis_replicas <= 3
    error_message = "redis_replicas must be between 1 and 3."
  }
}

variable "redis_storage_size" {
  description = "Persistent storage for the Redis data directory (AOF)."
  type        = string
  default     = "2Gi"
}

# --- Vault (secrets source — Terraform never holds secret values) ------------
variable "vault_addr" {
  description = "Address of the Vault server the laptop runs (see ../vault/vault.hcl). Terraform only records the address; it never authenticates to Vault and never reads secret values."
  type        = string
  default     = "http://127.0.0.1:8200"

  validation {
    condition     = can(regex("^https?://127\\.0\\.0\\.1:[0-9]+$", var.vault_addr))
    error_message = "vault_addr must be a localhost URL (http(s)://127.0.0.1:<port>). The lab is localhost-only."
  }
}

variable "vault_injected_secret_name" {
  description = "Name of the Kubernetes Secret the Vault Agent Injector creates in the namespace (campus-secrets). Terraform deployments read credentials from this Secret via valueFrom; Terraform does NOT create or manage the Secret itself, so no secret value ever enters Terraform state."
  type        = string
  default     = "campus-secrets"

  validation {
    condition     = can(regex("^[a-z0-9]([-a-z0-9]*[a-z0-9])?$", var.vault_injected_secret_name))
    error_message = "vault_injected_secret_name must be a valid DNS-1123 label."
  }
}

variable "storage_class_name" {
  description = "StorageClass for all PVCs. Minikube's default is \"standard\"."
  type        = string
  default     = "standard"
}

variable "enable_network_policies" {
  description = "Create the default-deny + explicit-allow NetworkPolicies. Keep true; the lab's defence is localhost-only binds plus these policies."
  type        = bool
  default     = true
}
