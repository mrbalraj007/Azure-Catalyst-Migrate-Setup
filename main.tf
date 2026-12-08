# Random suffix for unique Key Vault name if needed
resource "random_string" "kv_suffix" {
  length  = 4
  special = false
  upper   = false
  numeric = true
}

# Data source for existing Resource Group (created by script)
data "azurerm_resource_group" "migrate_rg" {
  name = var.resource_group_name
}

# Data source for existing Storage Account (created by script)
data "azurerm_storage_account" "migration_storage" {
  name                = var.storage_account_name
  resource_group_name = data.azurerm_resource_group.migrate_rg.name
}

# Data source for existing Migration Data Container (created by script)
data "azurerm_storage_container" "migration_container" {
  name                 = "migration-data"
  storage_account_name = data.azurerm_storage_account.migration_storage.name
}

# Data source for existing Terraform State Container (created by script)
data "azurerm_storage_container" "tfstate_container" {
  name                 = "tfstate"
  storage_account_name = data.azurerm_storage_account.migration_storage.name
}

# Recovery Services Vault for Azure Migrate (Site Recovery)
# Using lifecycle ignore_changes to handle pre-existing vault from previous runs
resource "azurerm_recovery_services_vault" "migrate_vault" {
  name                = "${var.project_name}-vault"
  resource_group_name = data.azurerm_resource_group.migrate_rg.name
  location            = data.azurerm_resource_group.migrate_rg.location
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

  lifecycle {
    ignore_changes = [
      # Ignore changes to these settings if vault already exists
      soft_delete_enabled,
      cross_region_restore_enabled,
      public_network_access_enabled,
      monitoring,
    ]
  }
}

# Site Recovery Fabric (VMware)
resource "azurerm_site_recovery_fabric" "vmware_fabric" {
  name                = "${var.project_name}-vmware-fabric"
  recovery_vault_name = azurerm_recovery_services_vault.migrate_vault.name
  resource_group_name = data.azurerm_resource_group.migrate_rg.name
  location            = data.azurerm_resource_group.migrate_rg.location
}

# Site Recovery Protection Container (VMware)
resource "azurerm_site_recovery_protection_container" "vmware_container" {
  name                 = "${var.project_name}-vmware-container"
  recovery_fabric_name = azurerm_site_recovery_fabric.vmware_fabric.name
  recovery_vault_name  = azurerm_recovery_services_vault.migrate_vault.name
  resource_group_name  = data.azurerm_resource_group.migrate_rg.name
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
  resource_group_name = data.azurerm_resource_group.migrate_rg.name
  location            = data.azurerm_resource_group.migrate_rg.location
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = var.tags
}

# Diagnostic Settings for Recovery Services Vault
# Note: retention_policy is deprecated when using log_analytics_workspace_id
# Retention is handled by the Log Analytics Workspace's retention_in_days setting (30 days)
# Using enabled_log blocks (new syntax, log blocks deprecated)
resource "azurerm_monitor_diagnostic_setting" "migrate_diagnostics" {
  name                       = "${var.project_name}-diagnostics"
  target_resource_id         = azurerm_recovery_services_vault.migrate_vault.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.migrate_logs.id

  enabled_log {
    category = "AzureSiteRecoveryJobs"
  }

  enabled_log {
    category = "AzureSiteRecoveryEvents"
  }

  enabled_log {
    category = "AzureSiteRecoveryReplicatedItems"
  }

  enabled_log {
    category = "AzureSiteRecoveryReplicationDataUploadRate"
  }

  enabled_log {
    category = "AzureSiteRecoveryReplicationStats"
  }

  metric {
    category = "AllMetrics"
    enabled  = true
  }
}

# Key Vault for storing migration secrets
resource "azurerm_key_vault" "migration_kv" {
  name                       = "${replace(var.storage_account_name, "st", "kv")}-${random_string.kv_suffix.result}"
  resource_group_name        = data.azurerm_resource_group.migrate_rg.name
  location                   = data.azurerm_resource_group.migrate_rg.location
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
  value        = data.azurerm_storage_account.migration_storage.primary_access_key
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
  scope                = data.azurerm_resource_group.migrate_rg.id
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
  scope                = data.azurerm_storage_account.migration_storage.id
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