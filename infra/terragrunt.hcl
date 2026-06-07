include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

terraform {
  source = "."
}

inputs = {
  # picks up hcloud_token, gh_token from root inputs automatically
  destroy_mode = false
}
