terraform {
  required_version = ">= 1.15.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.0"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 2.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }

  # Backend configuration - uses pre-created storage account from scripts/create-rg-storage.sh
  # Run the script first, then uncomment and update values below:
  # Using Azure AD authentication since storage account has shared key access disabled
  backend "azurerm" {
    resource_group_name  = "rg-azure-migrate-vmc-prod-ae-01"
    storage_account_name = "stprdmigration01"
    container_name       = "tfstate"
    key                  = "azure-migrate-vmc/terraform.tfstate"
    use_azuread_auth     = true
  }
}

provider "azurerm" {
  features {}
  subscription_id = var.subscription_id
  # Use Azure AD auth for storage operations (requires ARM_USE_AZUREAD=true env var)
  # Alternatively, login with: az login --service-principal -u $ARM_CLIENT_ID -p $ARM_CLIENT_SECRET --tenant $ARM_TENANT_ID
}

provider "azuread" {
  # Uses the same authentication as azurerm provider
}

provider "random" {}