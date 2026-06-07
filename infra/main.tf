variable "hcloud_token" { sensitive = true }
variable "gh_token" { sensitive = true }
variable "bunny_api_key" { sensitive = true }

variable "destroy_mode" {
  type    = bool
  default = false
}

module "kubernetes" {
  source  = "hcloud-k8s/kubernetes/hcloud"
  version = "4.0.0"

  cluster_name = "plfanzen-k8s"
  hcloud_token = var.hcloud_token

  cluster_kubeconfig_path  = "kubeconfig"
  cluster_talosconfig_path = "talosconfig"

  cilium_hubble_enabled            = true
  prometheus_operator_crds_enabled = false
  talos_backup_s3_enabled          = false

  cilium_helm_values = {
    localRedirectPolicies = {
      enabled = true
    }
  }

  talos_version = "v1.13.0"
  kubernetes_version = "1.35.4"


  talos_image_extensions = [
    "siderolabs/gvisor",
    "siderolabs/kata-containers",
    "siderolabs/qemu-guest-agent",
    "siderolabs/iscsi-tools",
    "siderolabs/nvme-cli",
    "siderolabs/util-linux-tools",
  ]

  control_plane_nodepools = [
    { name = "control", type = "cpx22", location = "nbg1", count = 3 }
  ]
  worker_nodepools = [
    { name = "worker", type = "cpx62", location = "nbg1", count = 3 }
  ]

  cluster_autoscaler_nodepools = var.destroy_mode ? [] : [
    {
      name     = "autoscaler"
      type     = "cpx52"
      location = "nbg1"
      min      = 0
      max      = 12
      labels   = { "autoscaler-node" = "true" }
      taints   = ["autoscaler-node=true:NoExecute"]
    }
  ]
  cluster_autoscaler_discovery_enabled = !var.destroy_mode

  talos_extra_inline_manifests = [
    {
      name     = "argocd-namespace"
      contents = <<-EOF
        apiVersion: v1
        kind: Namespace
        metadata:
          name: argocd
      EOF
    },
    {
      name     = "argo-repo"
      contents = <<-EOF
        apiVersion: v1
        kind: Secret
        metadata:
          name: plfanzen-cluster-config
          namespace: argocd
          labels:
            argocd.argoproj.io/secret-type: repository
        stringData:
          type: git
          url: https://github.com/plfanzen/cluster-config
          password: ${var.gh_token}
          username: plfanzen
      EOF
    },
    {
      name     = "cert-manager-namespace"
      contents = <<-EOF
        apiVersion: v1
        kind: Namespace
        metadata:
          name: cert-manager
      EOF
    },
    {
        name   = "cert-manager-dns-secret",
        contents = <<-EOF
          apiVersion: v1
          kind: Secret
          metadata:
            name: bunny-net-api-key
            namespace: cert-manager
          stringData:
            api-key: ${var.bunny_api_key}
        EOF
    },
    {
      name = "gvisor-runtimeclass",
      contents = <<-EOF
        apiVersion: node.k8s.io/v1
        kind: RuntimeClass
        metadata:
          name: gvisor
        handler: runsc
      EOF
    }
  ]
}

output "kubeconfig_data" {
  value     = module.kubernetes.kubeconfig_data
  sensitive = true
}
