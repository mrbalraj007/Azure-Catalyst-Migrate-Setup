# Azure Catalyst Migrate Setup - Terraform Configuration

This Terraform configuration creates the foundational infrastructure for **Azure Migrate (VMware Migration using Azure Site Recovery)** in the **DevOpsLearning** subscription using the **azure-devops-project** Service Principal.

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────────┐
│                    Subscription: DevOpsLearning                   │
├─────────────────────────────────────────────────────────────────┤
│  Resource Group: rg-azure-migrate-vmc-prod-ae-01 (Australia East)│
├─────────────────────────────────────────────────────────────────┤
│  ┌──────────────────┐  ┌────────────────────────────────────┐   │
│  │ Storage Account  │  │  Recovery Services Vault           │   │
│  │ stprdmigration01 │  │  migr-endgames-vault               │   │
│  │                  │  │                                    │   │
│  │ - migration-data │  │  ┌──────────────────────────────┐  │   │
│  │ - tfstate        │  │  │ Site Recovery Fabric         │  │   │
│  └──────────────────┘  │  │ migr-endgames-vmware-fabric  │  │   │
│         │              │  │  └────────────────────────────┘  │   │
│         ▼              │  │  ┌────────────────────────────┐  │   │
│  ┌──────────────────┐  │  │ Protection Container         │  │   │
│  │    Key Vault     │  │  │ migr-endgames-vmware-container│  │   │
│  │ kvprdmigration01 │  │  └────────────────────────────┘  │   │
│  │ (Secrets/Certs)  │  │  ┌────────────────────────────┐  │   │
│  └──────────────────┘  │  │ Replication Policy           │  │   │
│                        │  │ migr-endgames-vmware-policy  │  │   │
│  ┌──────────────────┐  │  └────────────────────────────┘  │   │
│  │ Log Analytics    │  └────────────────────────────────────┘   │
│  │ migr-endgames-logs                                   │
│  └──────────────────┘                                    │
└─────────────────────────────────────────────────────────────────┘
```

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
| `providers.tf` | Terraform and provider configuration (backend commented for first run) |
| `variables.tf` | Input variable definitions |
| `terraform.tfvars` | **Your values go here** (gitignored) |
| `main.tf` | Main resource definitions |
| `locals.tf` | Computed values and naming conventions |
| `outputs.tf` | Output values for reference |
| `.gitignore` | Files to exclude from version control |

## Usage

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
| Storage Account | `stprdmigration01` | Migration data + Terraform state |
| Storage Container | `migration-data` | Azure Migrate migration data |
| Storage Container | `tfstate` | Terraform remote state |
| Recovery Services Vault | `migr-endgames-vault` | Azure Site Recovery vault |
| Site Recovery Fabric | `migr-endgames-vmware-fabric` | VMware fabric registration |
| Protection Container | `migr-endgames-vmware-container` | VMware protection container |
| Replication Policy | `migr-endgames-vmware-policy` | VMware replication policy |
| Log Analytics Workspace | `migr-endgames-logs` | Monitoring and diagnostics |
| Key Vault | `kvprdmigration01-xxxx` | Secrets management |
| Diagnostic Settings | `migr-endgames-diagnostics` | Logs/metrics to Log Analytics |

## Connectivity Method: Public Endpoint

The configuration uses **Public Endpoint** connectivity:
- Storage account allows public access (with Azure Services bypass)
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
- Storage account uses HTTPS only, versioning enabled
- Key Vault has purge protection and soft delete
- RBAC used for Key Vault access (not access policies)
- Recovery Services Vault has soft delete enabled
- Cross-region restore enabled for disaster recovery

## Cleanup

```bash
# Destroy all resources
terraform destroy

# Or destroy specific resources
terraform destroy -target=azurerm_recovery_services_vault.migrate_vault
```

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
└── README.md             # This file
```

## Support

For issues with:
- **Terraform**: Check `terraform plan` output and provider docs
- **Azure Migrate/Site Recovery**: Azure Portal > Azure Migrate > Troubleshoot
- **Service Principal**: Azure AD > Enterprise Applications > azure-devops-project