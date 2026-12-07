# Random suffix for unique storage account name if needed
resource "random_string" "storage_suffix" {
  length  = 4
  special = false
  upper   = false
  numeric = true
}

# Resource Group
resource "azurerm_resource_group" "migrate_rg" {
  name     = var.resource_group_name
  location = var.resource_group_location
  tags     = var.tags
}

# Storage Account for Migration
resource "azurerm_storage_account" "migration_storage" {
  name                     = lower(var.storage_account_name)
  resource_group_name      = azurerm_resource_group.migrate_rg.name
  location                 = azurerm_resource_group.migrate_rg.location
  account_tier             = var.storage_account_tier
  account_replication_type = var.storage_account_replication_type
  tags                     = var.tags

  # Enable blob public access for migration (if needed for Public Endpoint)
  allow_nested_items_to_be_public = true

  # Network rules - Public Endpoint
  network_rules {
    default_action = "Allow"
    bypass         = ["AzureServices"]
  }

  # Enable versioning for migration data protection
  blob_properties {
    versioning_enabled  = true
    change_feed_enabled = true
  }

  lifecycle {
    prevent_destroy = true
  }
}

# Storage Container for Migration Data
resource "azurerm_storage_container" "migration_container" {
  name                  = "migration-data"
  storage_account_name  = azurerm_storage_account.migration_storage.name
  container_access_type = "private"
}

# Storage Container for Terraform State
resource "azurerm_storage_container" "tfstate_container" {
  name                  = "tfstate"
  storage_account_name  = azurerm_storage_account.migration_storage.name
  container_access_type = "private"
}

# Recovery Services Vault for Azure Migrate (Site Recovery)
resource "azurerm_recovery_services_vault" "migrate_vault" {
  name                = "${var.project_name}-vault"
  resource_group_name = azurerm_resource_group.migrate_rg.name
  location            = azurerm_resource_group.migrate_rg.location
  sku                 = "Standard"
  tags                = var.tags

  # Enable soft delete for protection
  soft_delete_enabled = true

  # Enable cross-region restore
  cross_region_restore_enabled = true

  # Public network access for Public Endpoint connectivity
  public_network_access_enabled = true

  # Monitoring settings
  monitoring {
    alerts_for_all_job_failures_enabled            = true
    alerts_for_critical_operation_failures_enabled = true
  }
}

# Site Recovery Fabric (VMware)
resource "azurerm_site_recovery_fabric" "vmware_fabric" {
  name                = "${var.project_name}-vmware-fabric"
  recovery_vault_name = azurerm_recovery_services_vault.migrate_vault.name
  resource_group_name = azurerm_resource_group.migrate_rg.name
  location            = azurerm_resource_group.migrate_rg.location
}

# Site Recovery Protection Container (VMware)
resource "azurerm_site_recovery_protection_container" "vmware_container" {
  name                 = "${var.project_name}-vmware-container"
  recovery_fabric_name = azurerm_site_recovery_fabric.vmware_fabric.name
  recovery_vault_name  = azurerm_recovery_services_vault.migrate_vault.name
  resource_group_name  = azurerm_resource_group.migrate_rg.name
}

# Site Recovery Replication Policy (VMware)
resource "azurerm_site_recovery_vmware_replication_policy" "vmware_policy" {
  name                                                 = "${var.project_name}-vmware-policy"
  recovery_vault_id                                    = azurerm_recovery_services_vault.migrate_vault.id
  application_consistent_snapshot_frequency_in_minutes = 60
  recovery_point_retention_in_minutes                  = 1440
}

# Log Analytics Workspace for Monitoring
resource "azurerm_log_analytics_workspace" "migrate_logs" {
  name                = "${var.project_name}-logs"
  resource_group_name = azurerm_resource_group.migrate_rg.name
  location            = azurerm_resource_group.migrate_rg.location
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = var.tags
}

# Diagnostic Settings for Recovery Services Vault
resource "azurerm_monitor_diagnostic_setting" "migrate_diagnostics" {
  name                       = "${var.project_name}-diagnostics"
  target_resource_id         = azurerm_recovery_services_vault.migrate_vault.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.migrate_logs.id

  log {
    category = "AzureSiteRecoveryJobs"
    enabled  = true

    retention_policy {
      enabled = true
      days    = 30
    }
  }

  log {
    category = "AzureSiteRecoveryEvents"
    enabled  = true

    retention_policy {
      enabled = true
      days    = 30
    }
  }

  log {
    category = "AzureSiteRecoveryReplicatedItems"
    enabled  = true

    retention_policy {
      enabled = true
      days    = 30
    }
  }

  log {
    category = "AzureSiteRecoveryReplicationDataUploadRate"
    enabled  = true

    retention_policy {
      enabled = true
      days    = 30
    }
  }

  log {
    category = "AzureSiteRecoveryReplicationStats"
    enabled  = true

    retention_policy {
      enabled = true
      days    = 30
    }
  }

  metric {
    category = "AllMetrics"
    enabled  = true

    retention_policy {
      enabled = true
      days    = 30
    }
  }
}

# Key Vault for storing migration secrets
resource "azurerm_key_vault" "migration_kv" {
  name                       = "${replace(var.storage_account_name, "st", "kv")}-${random_string.storage_suffix.result}"
  resource_group_name        = azurerm_resource_group.migrate_rg.name
  location                   = azurerm_resource_group.migrate_rg.location
  tenant_id                  = var.tenant_id
  sku_name                   = "standard"
  purge_protection_enabled   = true
  soft_delete_retention_days = 7
  enable_rbac_authorization  = true
  tags                       = var.tags

  network_acls {
    default_action = "Allow"
    bypass         = "AzureServices"
  }
}

# Key Vault Secret for Service Principal
resource "azurerm_key_vault_secret" "sp_client_secret" {
  name         = "sp-client-secret"
  value        = var.client_secret
  key_vault_id = azurerm_key_vault.migration_kv.id
  tags         = var.tags
}

# Key Vault Secret for Storage Account Key
resource "azurerm_key_vault_secret" "storage_account_key" {
  name         = "storage-account-key"
  value        = azurerm_storage_account.migration_storage.primary_access_key
  key_vault_id = azurerm_key_vault.migration_kv.id
  tags         = var.tags
}

# Key Vault Secret for Recovery Services Vault ID
resource "azurerm_key_vault_secret" "recovery_vault_id" {
  name         = "recovery-vault-id"
  value        = azurerm_recovery_services_vault.migrate_vault.id
  key_vault_id = azurerm_key_vault.migration_kv.id
  tags         = var.tags
}

# Key Vault Secret for Recovery Services Vault Name
resource "azurerm_key_vault_secret" "recovery_vault_name" {
  name         = "recovery-vault-name"
  value        = azurerm_recovery_services_vault.migrate_vault.name
  key_vault_id = azurerm_key_vault.migration_kv.id
  tags         = var.tags
}

# Role Assignment for Service Principal on Resource Group
resource "azurerm_role_assignment" "sp_rg_contributor" {
  scope                = azurerm_resource_group.migrate_rg.id
  role_definition_name = "Contributor"
  principal_id         = data.azuread_service_principal.migrate_sp.object_id
}

# Role Assignment for Service Principal on Key Vault
resource "azurerm_role_assignment" "sp_kv_secrets_user" {
  scope                = azurerm_key_vault.migration_kv.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = data.azuread_service_principal.migrate_sp.object_id
}

# Role Assignment for Service Principal on Storage Account
resource "azurerm_role_assignment" "sp_storage_blob_contributor" {
  scope                = azurerm_storage_account.migration_storage.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azuread_service_principal.migrate_sp.object_id
}

# Role Assignment for Service Principal on Recovery Services Vault
resource "azurerm_role_assignment" "sp_recovery_vault_contributor" {
  scope                = azurerm_recovery_services_vault.migrate_vault.id
  role_definition_name = "Contributor"
  principal_id         = data.azuread_service_principal.migrate_sp.object_id
}

# Data source for Service Principal
data "azuread_service_principal" "migrate_sp" {
  client_id = var.client_id
}