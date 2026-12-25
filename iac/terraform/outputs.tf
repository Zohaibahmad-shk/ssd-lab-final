# outputs.tf — Phase 5, CYC386 SSD Lab Final
#
# Only non-sensitive values are output. NO secret, password, token or
# credential is ever output by this module — Vault holds those, and the
# Vault Agent Injector delivers them to pods directly.

output "namespace" {
  description = "Namespace the platform was provisioned into."
  value       = kubernetes_namespace.campus_events.metadata[0].name
}

output "kafka_service" {
  description = "In-cluster DNS name of the Kafka broker (SASL_SSL, port 9092)."
  value       = "kafka.${kubernetes_namespace.campus_events.metadata[0].name}.svc.cluster.local:9092"
}

output "kafka_topics" {
  description = "Topics the platform is configured for. ACLs are applied on the laptop after first boot."
  value       = var.kafka_topics
}

output "pulsar_service" {
  description = "In-cluster DNS name of the Pulsar broker (port 6650) and admin API (port 8080)."
  value       = "pulsar.${kubernetes_namespace.campus_events.metadata[0].name}.svc.cluster.local:6650"
}

output "pulsar_admin_service" {
  description = "In-cluster DNS name of the Pulsar admin API."
  value       = "pulsar.${kubernetes_namespace.campus_events.metadata[0].name}.svc.cluster.local:8080"
}

output "redis_service" {
  description = "In-cluster DNS name of Redis (port 6379, password from Vault)."
  value       = "redis.${kubernetes_namespace.campus_events.metadata[0].name}.svc.cluster.local:6379"
}

output "vault_addr" {
  description = "Vault address the deployments expect (localhost only)."
  value       = var.vault_addr
}

output "vault_injected_secret_name" {
  description = "Name of the Secret the Vault Agent Injector must create before the pods can start."
  value       = var.vault_injected_secret_name
}

output "service_account" {
  description = "ServiceAccount the application workloads run as (bound to the Vault Kubernetes auth role campus-events-app)."
  value       = kubernetes_service_account.app.metadata[0].name
}

output "network_policies_enabled" {
  description = "Whether the default-deny + explicit-allow NetworkPolicies were created."
  value       = var.enable_network_policies
}
