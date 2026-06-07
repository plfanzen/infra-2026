include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

terraform {
  source = "."
}

dependency "infra" {
  config_path = "../infra"

  mock_outputs_allowed_terraform_commands = ["validate"]
  mock_outputs = {
    kubeconfig_data = {
      server = "https://mock:6443"
      cert   = "bW9jaw=="
      key    = "bW9jaw=="
      ca     = "bW9jaw=="
    }
  }
}

inputs = {
  kubeconfig_server = dependency.infra.outputs.kubeconfig_data.server
  kubeconfig_cert   = dependency.infra.outputs.kubeconfig_data.cert
  kubeconfig_key    = dependency.infra.outputs.kubeconfig_data.key
  kubeconfig_ca     = dependency.infra.outputs.kubeconfig_data.ca
}
