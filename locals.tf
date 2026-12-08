locals {
  # Computed values
  resource_group = {
    name     = var.resource_group_name
    location = var.resource_group_location
  }

  storage_account = {
    name                     = lower(var.storage_account_name)
    tier                     = var.storage_account_tier
    replication_type         = var.storage_account_replication_type
    allow_public_access      = false  # Blob anonymous access disabled
    allow_shared_key_access  = false  # Storage account key access disabled
    versioning_enabled       = false  # Blob versioning disabled
    change_feed_enabled      = false  # Change feed disabled
  }

  migrate_project = {
    name      = var.project_name
    geography = var.geography
    location  = var.resource_group_location
  }

  # Naming conventions
  naming = {
    log_analytics_workspace = "${var.project_name}-logs"
    key_vault               = "${replace(var.storage_account_name, "st", "kv")}-${random_string.kv_suffix.result}"
    recovery_vault          = "${var.project_name}-vault"
    vmware_fabric           = "${var.project_name}-vmware-fabric"
    vmware_container        = "${var.project_name}-vmware-container"
    vmware_policy           = "${var.project_name}-vmware-policy"
    diagnostic_setting      = "${var.project_name}-diagnostics"
  }

  # Tags with additional computed tags
  common_tags = merge(var.tags, {
    "DeploymentDate" = timestamp()
  })
}