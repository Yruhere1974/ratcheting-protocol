# The dev environment. Keep environment files thin: they call modules in ../../modules with dev's values.
terraform {
  required_version = ">= 1.6.0"
  # required_providers { azurerm = { source = "hashicorp/azurerm", version = "~> 4.0" } }
}

locals {
  environment = "dev"
  tags = {
    environment = "dev"
    managed_by  = "terraform"
    # owner = "...", cost_centre = "..."
  }
}

# module "app_platform" {
#   source      = "../../modules/app_platform"
#   environment = local.environment
#   tags        = local.tags
# }
