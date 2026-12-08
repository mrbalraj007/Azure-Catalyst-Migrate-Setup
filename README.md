# Azure Catalyst Migrate Setup - Terraform Configuration

This Terraform configuration creates the foundational infrastructure for **Azure Migrate (VMware Migration using Azure Site Recovery)** in the **DevOpsLearning** subscription using the **azure-devops-project** Service Principal.

## Architecture Overview

```mermaid
graph TB
    subgraph SUB["Subscription: DevOpsLearning"]
        RG["Resource Group: rg-azure-migrate-vmc-prod-ae-01 (Australia East)"]
        
        subgraph RG["Resource Group"]
            direction TB
            
            subgraph STORAGE["Storage Account: stprdmigration01"]
                MC[("migration-data<br/>container")]
                TC[("tfstate<br/>container")]
            end
            
            subgraph RSV["Recovery Services Vault: migr-endgames-vault"]
                direction TB
                FABRIC["Site Recovery Fabric<br/>migr-endgames-vmware-fabric"]
                CONTAINER["Protection Container<br/>migr-endgames-vmware-container"]
                POLICY["Replication Policy<br/>migr-endgames-vmware-policy"]
            end
            
            KV["Key Vault: kvprdmigration01-xxxx<br/>(Secrets/Certs)"]
            LAW["Log Analytics Workspace<br/>migr-endgames-logs"]
        end
        
        STORAGE --> KV
        RSV --> LAW
    end
```

**Resource Details:**

| Resource | Name | Purpose |
|----------|------|---------|
| Resource Group | `rg-azure-migrate-vmc-prod-ae-01` | Container for all resources |
| Storage Account | `stprdmigration01` | Migration data + Terraform state (shared key access disabled, blob public access disabled, versioning disabled, change feed disabled) |
| Storage Container | `migration-data` | Azure Migrate migration data (private access) |
| Storage Container | `tfstate` | Terraform remote state (private access) |
| Recovery Services Vault | `migr-endgames-vault` | Azure Site Recovery vault |
| Site Recovery Fabric | `migr-endgames-vmware-fabric` | VMware fabric registration |
| Protection Container | `migr-endgames-vmware-container` | VMware protection container |
| Replication Policy | `migr-endgames-vmware-policy` | VMware replication policy |
| Log Analytics Workspace | `migr-endgames-logs` | Monitoring and diagnostics |
| Key Vault | `kvprdmigration01-xxxx` | Secrets management |
| Diagnostic Settings | `migr-endgames-diagnostics` | Logs/metrics to Log Analytics |

## Prerequisites

1. **Azure CLI** installed and authenticated
2. **Terraform** >= 1.5.0 installed
3. **Service Principal** `azure-devops-project` with Contributor access on the subscription
4. **Subscription ID**: DevOpsLearning

## Service Principal Setup

The Service Principal `azure-devops-project` needs the following permissions:
- **Contributor** on the subscription or resource group
- **Key Vault Secrets User** on the Key Vault
- **Storage Blob Data Contributor** on the storage account
- **Contributor** on the Recovery Services Vault

```bash
# Login with Service Principal
az login --service-principal -u <client-id> -p <client-secret> --tenant <tenant-id>

# Set subscription
az account set --subscription "DevOpsLearning"
```

## Configuration Files

| File | Description |
|------|-------------|
| `providers.tf` | Terraform and provider configuration (backend uses pre-created storage) |
| `variables.tf` | Input variable definitions |
| `terraform.tfvars` | **Your values go here** (gitignored) |
| `main.tf` | Main resource definitions |
| `locals.tf` | Computed values and naming conventions |
| `outputs.tf` | Output values for reference |
| `.gitignore` | Files to exclude from version control |
| `scripts/create-rg-storage.sh` | **Bash script to create RG & Storage Account first** |
| `scripts/delete-rg-storage.sh` | **Bash script to delete RG & all resources** |

## Usage

### Option 1: Using the Bash Script (Recommended - Creates RG & Storage First)

This approach creates the resource group and storage account using Azure CLI first, then uses those values in Terraform.

#### 1. Run the Creation Script

```bash
./scripts/create-rg-storage.sh \
  -s "your-subscription-id" \
  -t "your-tenant-id" \
  -c "your-sp-client-id" \
  -p "your-sp-client-secret"
```

Or use environment variables:
```bash
export ARM_SUBSCRIPTION_ID="your-subscription-id"
export ARM_TENANT_ID="your-tenant-id"
export ARM_CLIENT_ID="your-sp-client-id"
export ARM_CLIENT_SECRET="your-sp-client-secret"
./scripts/create-rg-storage.sh
```

The script will:
- Authenticate with the Service Principal
- Create the resource group (if not exists)
- Create the storage account with globally unique name check
- **Disable versioning and change feed** (per security requirements)
- **Disable shared key access and blob public access** (per security requirements)
- Create containers: `migration-data` and `tfstate` using Azure AD auth
- Output the exact values to use in `terraform.tfvars` and `providers.tf`

**Important:** The storage account is created with **shared key access disabled**. You must grant the Service Principal `Storage Blob Data Contributor` role on the storage account before running Terraform:

```bash
# Run this after the script creates the storage account (requires Owner or User Access Administrator on subscription)
az role assignment create \
  --assignee <your-sp-client-id> \
  --role "Storage Blob Data Contributor" \
  --scope /subscriptions/<subscription-id>/resourceGroups/<resource-group-name>/providers/Microsoft.Storage/storageAccounts/<storage-account-name>
```

Wait 1-2 minutes for the role assignment to propagate, then proceed.

#### 2. Configure Terraform Variables

Copy the output values from the script into `terraform.tfvars`:
```bash
cp terraform.tfvars.example terraform.tfvars
# Edit with the values from script output
```

#### 3. Update providers.tf Backend

Uncomment the backend block in `providers.tf` with the values from script output (includes `use_azuread_auth = true`):
```hcl
backend "azurerm" {
  resource_group_name  = "rg-azure-migrate-vmc-prod-ae-01"
  storage_account_name = "stprdmigration01"
  container_name       = "tfstate"
  key                  = "azure-migrate-vmc/terraform.tfstate"
  use_azuread_auth     = true
}
```

#### 4. Initialize and Apply Terraform

**Important:** Set `ARM_USE_AZUREAD=true` for Azure AD authentication (required since shared key access is disabled):

```bash
export ARM_USE_AZUREAD=true
terraform init
terraform plan
terraform apply
```

---

### Option 2: Pure Terraform (Original Method)

### 1. Configure Variables

Copy `terraform.tfvars.example` to `terraform.tfvars` and fill in your values:

```bash
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your actual values
```

**Required values in `terraform.tfvars`:**
```hcl
subscription_id = "your-subscription-id"
tenant_id       = "your-tenant-id"
client_id       = "your-sp-client-id"
client_secret   = "your-sp-client-secret"
```

### 2. Initialize Terraform

```bash
terraform init
```

This will:
- Initialize the Azure provider
- Configure the remote state backend (storage account must exist first run)

### 3. First Run - Create Storage Account for State

On the **first run only**, the storage account for Terraform state doesn't exist yet. You have two options:

**Option A: Two-step process (Recommended)**
```bash
# Step 1: Create only the resource group and storage account
terraform apply -target=azurerm_resource_group.migrate_rg -target=azurerm_storage_account.migration_storage

# Step 2: Uncomment backend in providers.tf, then re-initialize
terraform init -reconfigure

# Step 3: Apply remaining resources
terraform apply
```

**Option B: Local state first, then migrate**
```bash
# Backend is already commented out in providers.tf
terraform init
terraform apply
# Uncomment backend in providers.tf, run terraform init -reconfigure to migrate state
```

### 4. Plan and Apply

```bash
# Review the plan
terraform plan

# Apply changes
terraform apply
```

### 5. Verify Deployment

```bash
# Check outputs
terraform output

# Verify resources in Azure
az group show -n rg-azure-migrate-vmc-prod-ae-01
az recovery-services vault show -g rg-azure-migrate-vmc-prod-ae-01 -n migr-endgames-vault
```

## Resources Created

| Resource | Name | Purpose |
|----------|------|---------|
| Resource Group | `rg-azure-migrate-vmc-prod-ae-01` | Container for all resources |
| Storage Account | `stprdmigration01` | Migration data + Terraform state (shared key access disabled, blob public access disabled, versioning disabled, change feed disabled) |
| Storage Container | `migration-data` | Azure Migrate migration data (private access) |
| Storage Container | `tfstate` | Terraform remote state (private access) |
| Recovery Services Vault | `migr-endgames-vault` | Azure Site Recovery vault |
| Site Recovery Fabric | `migr-endgames-vmware-fabric` | VMware fabric registration |
| Protection Container | `migr-endgames-vmware-container` | VMware protection container |
| Replication Policy | `migr-endgames-vmware-policy` | VMware replication policy |
| Log Analytics Workspace | `migr-endgames-logs` | Monitoring and diagnostics |
| Key Vault | `kvprdmigration01-xxxx` | Secrets management |
| Diagnostic Settings | `migr-endgames-diagnostics` | Logs/metrics to Log Analytics |

## Connectivity Method: Public Endpoint

The configuration uses **Public Endpoint** connectivity:
- Storage account allows public access (with Azure Services bypass), but **shared key access and blob anonymous access are disabled**
- Key Vault allows public access (with Azure Services bypass)
- Recovery Services Vault has public network access enabled
- No Private Endpoints or Private DNS Zones created

To switch to **Private Endpoint**, modify `terraform.tfvars`:
```hcl
connectivity_method = "Private Endpoint"
```
And update the network rules in `main.tf` accordingly.

## Azure Migrate Next Steps

After Terraform deployment:

1. **Download the Azure Migrate Appliance** (OVA) from the Azure Portal
   - Go to Azure Migrate > Discover > Download appliance
   
2. **Deploy the OVA** in your VMware environment (vCenter/ESXi)
   - Import the OVA template
   - Configure network settings (DHCP or static IP)
   
3. **Configure the Appliance**:
   - Open the appliance web interface (port 443)
   - Register with Azure using the Recovery Services Vault credentials
   - Key Vault: `kvprdmigration01-xxxx`
   - Secrets: `sp-client-secret`, `recovery-vault-id`, `recovery-vault-name`
   - **Note:** Storage account key secret is NOT stored (shared key access disabled). Use Azure AD authentication for the appliance.

4. **Start Discovery** in Azure Migrate portal
   - The appliance will discover VMware VMs
   - Discovery data sent to Recovery Services Vault

5. **Create Assessment** for your VMware VMs
   - Use Azure Migrate assessment to evaluate readiness

6. **Enable Migration** and start replicating
   - Configure replication using the replication policy
   - Start initial replication
   - Test failover when ready

## Security Considerations

- All sensitive values in `terraform.tfvars` (never commit this file)
- Service Principal credentials stored in Key Vault
- Storage account uses HTTPS only, **versioning disabled, shared key access disabled, blob public access disabled**
- Key Vault has purge protection and soft delete
- RBAC used for Key Vault access (not access policies)
- Recovery Services Vault has soft delete enabled
- Cross-region restore enabled for disaster recovery
- Terraform backend uses Azure AD authentication (`use_azuread_auth = true`)
- Service Principal requires `Storage Blob Data Contributor` role on storage account

## Cleanup

### Option 1: Using Terraform (Recommended for Terraform-managed resources)

```bash
# Destroy all resources
terraform destroy

# Or destroy specific resources
terraform destroy -target=azurerm_recovery_services_vault.migrate_vault
```

### Option 2: Using the Bash Script (For complete RG deletion including non-Terraform resources)

The `delete-rg-storage.sh` script deletes the entire resource group and ALL resources within it, including any resources created outside of Terraform (e.g., manually created resources, resources from other tools).

```bash
# With confirmation prompts (interactive)
./scripts/delete-rg-storage.sh \
  -s "your-subscription-id" \
  -t "your-tenant-id" \
  -c "your-sp-client-id" \
  -p "your-sp-client-secret"

# Force mode (non-interactive, for automation)
./scripts/delete-rg-storage.sh \
  -s "your-subscription-id" \
  -t "your-tenant-id" \
  -c "your-sp-client-id" \
  -p "your-sp-client-secret" \
  -f

# Don't wait for completion
./scripts/delete-rg-storage.sh \
  -s "your-subscription-id" \
  -t "your-tenant-id" \
  -c "your-sp-client-id" \
  -p "your-sp-client-secret" \
  --no-wait
```

**The script will:**
- List all resources in the resource group before deletion
- Check for and remove management locks
- Purge Key Vaults (required before RG deletion)
- Delete the entire resource group and all contents
- Verify deletion completed

⚠️ **WARNING**: This is a DESTRUCTIVE operation that cannot be undone!

## Troubleshooting

### State Lock Issues
```bash
# Force unlock if stuck
terraform force-unlock <lock-id>
```

### Provider Authentication
```bash
# Verify SP works
az ad sp show --id <client-id>
az role assignment list --assignee <client-id>
```

### Storage Account Authentication (403 KeyBasedAuthenticationNotPermitted)

**Problem:** Terraform fails with "Key based authentication is not permitted on this storage account"

**Solution:** The storage account has shared key access disabled. You must:

1. **Grant Storage Blob Data Contributor role** to the Service Principal:
   ```bash
   az role assignment create \
     --assignee <sp-client-id> \
     --role "Storage Blob Data Contributor" \
     --scope /subscriptions/<sub-id>/resourceGroups/<rg-name>/providers/Microsoft.Storage/storageAccounts/<storage-name>
   ```

2. **Wait 1-2 minutes** for role assignment propagation

3. **Set ARM_USE_AZUREAD=true** before running Terraform:
   ```bash
   export ARM_USE_AZUREAD=true
   terraform init -reconfigure
   terraform plan
   terraform apply
   ```

4. **Verify backend config** in `providers.tf` has `use_azuread_auth = true`

### Storage Account Name Conflicts
Storage account names must be globally unique. If `stprdmigration01` is taken, modify in `terraform.tfvars`:
```hcl
storage_account_name = "stprdmigration01unique"
```

### Recovery Services Vault Registration
If the appliance fails to register:
1. Check Key Vault secrets are accessible
2. Verify SP has Contributor on Recovery Services Vault
3. Check firewall/network rules allow public access

## File Structure

```
.
├── providers.tf          # Provider & backend config
├── variables.tf          # Variable definitions
├── terraform.tfvars      # Your values (gitignored)
├── terraform.tfvars.example  # Example values
├── main.tf               # Resource definitions
├── locals.tf             # Computed values
├── outputs.tf            # Output values
├── .gitignore            # Git ignore rules
├── README.md             # This file
└── scripts/
    ├── create-rg-storage.sh   # Bash script to create RG & Storage first
    └── delete-rg-storage.sh   # Bash script to delete RG & all resources
```

## Support

For issues with:
- **Terraform**: Check `terraform plan` output and provider docs
- **Azure Migrate/Site Recovery**: Azure Portal > Azure Migrate > Troubleshoot
- **Service Principal**: Azure AD > Enterprise Applications > azure-devops-project