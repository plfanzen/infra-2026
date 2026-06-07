variable "kubeconfig_server"      {}
variable "kubeconfig_cert"        { sensitive = true }
variable "kubeconfig_key"         { sensitive = true }
variable "kubeconfig_ca"          { sensitive = true }
variable "github_oauth_client_id" { sensitive = true }
variable "github_oauth_client_secret" { sensitive = true }
variable "argocd_url"             {}
variable "gh_token"               { sensitive = true }

terraform {
  required_providers {
    kubectl = {
      source  = "gavinbunney/kubectl"
      version = ">= 1.7.0"
    }
  }
}

provider "kubernetes" {
  host                   = var.kubeconfig_server
  client_certificate     = var.kubeconfig_cert
  client_key             = var.kubeconfig_key
  cluster_ca_certificate = var.kubeconfig_ca
}

provider "kubectl" {
  host                   = var.kubeconfig_server
  client_certificate     = var.kubeconfig_cert
  client_key             = var.kubeconfig_key
  cluster_ca_certificate = var.kubeconfig_ca
}

data "http" "argocd_install" {
  url = "https://raw.githubusercontent.com/argoproj/argo-cd/refs/tags/v3.3.9/manifests/ha/install.yaml"
}

locals {
  cluster_scoped_kinds = toset([
    "Namespace",
    "ClusterRole",
    "ClusterRoleBinding",
    "CustomResourceDefinition",
    "ValidatingWebhookConfiguration",
    "MutatingWebhookConfiguration",
  ])

  argocd_manifests_raw = [
    for doc in split("---", data.http.argocd_install.body) :
    yamldecode(doc)
    if trimspace(doc) != "" && trimspace(doc) != "\n"
  ]

  argocd_manifests = [
    for manifest in local.argocd_manifests_raw : merge(manifest, {
      metadata = merge(manifest.metadata, {
        namespace = contains(local.cluster_scoped_kinds, manifest.kind) ? null : try(manifest.metadata.namespace, "argocd")
      })
    })
  ]
}

resource "kubernetes_manifest" "argocd" {
  for_each = {
    for manifest in local.argocd_manifests :
    "${manifest.kind}/${coalesce(manifest.metadata.namespace, "cluster")}/${manifest.metadata.name}" => manifest
  }

  manifest   = each.value
}


resource "kubectl_manifest" "argocd_application_plfanzen" {
  yaml_body = <<-YAML
    apiVersion: argoproj.io/v1alpha1
    kind: Application
    metadata:
      name: cluster-config
      namespace: argocd
    spec:
      project: default
      source:
        repoURL: https://github.com/plfanzen/cluster-config
        targetRevision: HEAD
        path: apps/templates
      destination:
        server: https://kubernetes.default.svc
        namespace: default
      syncPolicy:
        automated:
          prune: true
          selfHeal: true
        syncOptions:
          - CreateNamespace=true
  YAML

  depends_on = [kubernetes_manifest.argocd]
}

resource "kubernetes_secret_v1" "argocd_github_oauth" {
  metadata {
    name      = "argocd-github-oauth"
    namespace = "argocd"
    labels = {
      "app.kubernetes.io/part-of" = "argocd"
    }
  }

  data = {
    "clientSecret" = var.github_oauth_client_secret
  }

  depends_on = [kubernetes_manifest.argocd]
}
