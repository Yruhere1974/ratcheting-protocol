# RATCHET: backend not configured
# Phase 1 step 5: configure remote state for the production environment, then delete the line above.
# CI (infra-plan) fails until every environment has a real backend, so state can never silently live on a runner.
#
# Azure:  terraform { backend "azurerm" { resource_group_name = "..." storage_account_name = "..." container_name = "tfstate" key = "production.tfstate" use_oidc = true } }
# AWS:    terraform { backend "s3" { bucket = "..." key = "production.tfstate" region = "..." dynamodb_table = "..." } }
# HCP:    terraform { cloud { organization = "..." workspaces { name = "production" } } }
