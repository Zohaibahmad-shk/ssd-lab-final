# providers.tf — Phase 5, CYC386 SSD Lab Final
#
# Providers used here are LOCAL ONLY:
#   - kubernetes : talks to the local Minikube cluster (context "minikube")
#   - null       : ordering / dependency notes only, no resources created
#   - local      : renders local files (e.g. a generated Vault policy bundle)
#
# NO cloud provider is configured. No cloud credentials exist in this repo
# and none are needed: the whole lab runs on the student's laptop in
# Minikube (see ../k8s/README.md). If a cloud provider is ever added, it
# must go in a separate file with its own credentials handling — never in
# this file.

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.35"
    }
    null = {
      source  = "hashicorp/null"
      version = "~> 3.2"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }

  # Local state on purpose. The lab is a single laptop; there is no remote
  # backend, no shared state, and no state file committed to the repo.
  # .gitignore must exclude *.tfstate and *.tfstate.backup.
  backend "local" {}
}

provider "kubernetes" {
  # Uses the kubeconfig Minikube writes on the laptop (~/.kube/config).
  # The context name is "minikube" by default; override with
  # -var kube_context=... or terraform.tfvars if the laptop uses another.
  config_path    = var.kubeconfig_path
  config_context = var.kube_context
}

provider "null" {}

provider "local" {}
