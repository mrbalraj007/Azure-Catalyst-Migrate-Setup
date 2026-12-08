output "resource_group_id" {
  description = "Resource Group ID"
  value       = data.azurerm_resource_group.migrate_rg.id
}

output "resource_group_name" {
  description = "Resource Group Name"
  value       = data.azurerm_resource_group.migrate_rg.name
}

output "storage_account_name" {
  description = "Storage Account Name"
  value       = data.azurerm_storage_account.migration_storage.name
}

output "storage_account_id" {
  description = "Storage Account ID"
  value       = data.azurerm_storage_account.migration_storage.id
}

output "storage_account_primary_key" {
  description = "Storage Account Primary Access Key (sensitive)"
  value       = data.azurerm_storage_account.migration_storage.primary_access_key
  sensitive   = true
}

output "storage_account_primary_blob_endpoint" {
  description = "Storage Account Primary Blob Endpoint"
  value       = data.azurerm_storage_account.migration_storage.primary_blob_endpoint
}

output "migration_container_name" {
  description = "Migration Storage Container Name"
  value       = data.azurerm_storage_container.migration_container.name
}

output "tfstate_container_name" {
  description = "Terraform State Storage Container Name"
  value       = data.azurerm_storage_container.tfstate_container.name
}

output "recovery_services_vault_name" {
  description = "Recovery Services Vault Name"
  value       = azurerm_recovery_services_vault.migrate_vault.name
}

output "recovery_services_vault_id" {
  description = "Recovery Services Vault ID"
  value       = azurerm_recovery_services_vault.migrate_vault.id
}

output "recovery_services_vault_location" {
  description = "Recovery Services Vault Location"
  value       = azurerm_recovery_services_vault.migrate_vault.location
}

output "vmware_fabric_name" {
  description = "VMware Fabric Name"
  value       = azurerm_site_recovery_fabric.vmware_fabric.name
}

output "vmware_fabric_id" {
  description = "VMware Fabric ID"
  value       = azurerm_site_recovery_fabric.vmware_fabric.id
}

output "vmware_container_name" {
  description = "VMware Protection Container Name"
  value       = azurerm_site_recovery_protection_container.vmware_container.name
}

output "vmware_container_id" {
  description = "VMware Protection Container ID"
  value       = azurerm_site_recovery_protection_container.vmware_container.id
}

output "vmware_policy_name" {
  description = "VMware Replication Policy Name"
  value       = azurerm_site_recovery_vmware_replication_policy.vmware_policy.name
}

output "vmware_policy_id" {
  description = "VMware Replication Policy ID"
  value       = azurerm_site_recovery_vmware_replication_policy.vmware_policy.id
}

output "log_analytics_workspace_id" {
  description = "Log Analytics Workspace ID"
  value       = azurerm_log_analytics_workspace.migrate_logs.id
}

output "log_analytics_workspace_name" {
  description = "Log Analytics Workspace Name"
  value       = azurerm_log_analytics_workspace.migrate_logs.name
}

output "key_vault_name" {
  description = "Key Vault Name"
  value       = azurerm_key_vault.migration_kv.name
}

output "key_vault_id" {
  description = "Key Vault ID"
  value       = azurerm_key_vault.migration_kv.id
}

output "key_vault_uri" {
  description = "Key Vault URI"
  value       = azurerm_key_vault.migration_kv.vault_uri
}

output "service_principal_object_id" {
  description = "Service Principal Object ID"
  value       = data.azuread_service_principal.migrate_sp.object_id
}