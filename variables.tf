variable "subscription_id" {
  description = "Azure Subscription ID for DevOpsLearning"
  type        = string
}

variable "tenant_id" {
  description = "Azure AD Tenant ID"
  type        = string
}

variable "client_id" {
  description = "Service Principal Client ID (azure-devops-project)"
  type        = string
}

variable "client_secret" {
  description = "Service Principal Client Secret"
  type        = string
  sensitive   = true
}

variable "resource_group_name" {
  description = "Name of the resource group"
  type        = string
  default     = "rg-azure-migrate-vmc-prod-ae-01"
}

variable "resource_group_location" {
  description = "Location for the resource group"
  type        = string
  default     = "Australia East"
}

variable "project_name" {
  description = "Azure Migrate project name"
  type        = string
  default     = "migr-endgames"
}

variable "geography" {
  description = "Azure Geography for the project"
  type        = string
  default     = "Australia"
}

variable "storage_account_name" {
  description = "Name of the storage account for migration"
  type        = string
  default     = "stprdmigration01"
}

variable "storage_account_tier" {
  description = "Storage account tier"
  type        = string
  default     = "Standard"
}

variable "storage_account_replication_type" {
  description = "Storage account replication type"
  type        = string
  default     = "LRS"
}

variable "connectivity_method" {
  description = "Connectivity method for Azure Migrate (Public Endpoint or Private Endpoint)"
  type        = string
  default     = "Public Endpoint"
}

variable "tags" {
  description = "Common tags for all resources"
  type        = map(string)
  default = {
    Environment = "prod"
    Project     = "azure-migrate-vmc"
    ManagedBy   = "terraform"
    Owner       = "dc-ops"
  }
}