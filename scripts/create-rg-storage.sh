#!/bin/bash
#
# Azure Resource Group and Storage Account Creation Script
# This script creates the resource group and storage account first,
# then outputs the values for use in Terraform configuration.
#
# Usage: ./scripts/create-rg-storage.sh [options]
# Options:
#   -s, --subscription-id     Azure Subscription ID (required)
#   -t, --tenant-id           Azure Tenant ID (required)
#   -c, --client-id           Service Principal Client ID (required)
#   -p, --client-secret       Service Principal Client Secret (required)
#   -g, --resource-group      Resource Group name (default: rg-azure-migrate-vmc-prod-ae-01)
#   -l, --location            Location (default: Australia East)
#   -n, --storage-account     Storage Account name (default: stprdmigration01)
#   -h, --help                Show this help message
#
# Prerequisites:
#   - Azure CLI installed and authenticated
#   - Service Principal with Contributor role on subscription
#

set -euo pipefail

# Default values
RESOURCE_GROUP_NAME="rg-azure-migrate-vmc-prod-ae-01"
LOCATION="Australia East"
STORAGE_ACCOUNT_NAME="stprdmigration01"
STORAGE_ACCOUNT_TIER="Standard"
STORAGE_REPLICATION="LRS"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Function to print colored output
print_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Function to show usage
show_usage() {
    cat << EOF
Usage: $0 [options]

Options:
  -s, --subscription-id     Azure Subscription ID (required)
  -t, --tenant-id           Azure Tenant ID (required)
  -c, --client-id           Service Principal Client ID (required)
  -p, --client-secret       Service Principal Client Secret (required)
  -g, --resource-group      Resource Group name (default: rg-azure-migrate-vmc-prod-ae-01)
  -l, --location            Location (default: Australia East)
  -n, --storage-account     Storage Account name (default: stprdmigration01)
  -h, --help                Show this help message

Environment Variables (alternative to flags):
  ARM_SUBSCRIPTION_ID
  ARM_TENANT_ID
  ARM_CLIENT_ID
  ARM_CLIENT_SECRET

Example:
  $0 -s "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx" \\
     -t "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx" \\
     -c "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx" \\
     -p "your-client-secret"
EOF
}

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -s|--subscription-id)
            SUBSCRIPTION_ID="$2"
            shift 2
            ;;
        -t|--tenant-id)
            TENANT_ID="$2"
            shift 2
            ;;
        -c|--client-id)
            CLIENT_ID="$2"
            shift 2
            ;;
        -p|--client-secret)
            CLIENT_SECRET="$2"
            shift 2
            ;;
        -g|--resource-group)
            RESOURCE_GROUP_NAME="$2"
            shift 2
            ;;
        -l|--location)
            LOCATION="$2"
            shift 2
            ;;
        -n|--storage-account)
            STORAGE_ACCOUNT_NAME="$2"
            shift 2
            ;;
        -h|--help)
            show_usage
            exit 0
            ;;
        *)
            print_error "Unknown option: $1"
            show_usage
            exit 1
            ;;
    esac
done

# Check for environment variables if not provided via flags
SUBSCRIPTION_ID="${SUBSCRIPTION_ID:-${ARM_SUBSCRIPTION_ID:-}}"
TENANT_ID="${TENANT_ID:-${ARM_TENANT_ID:-}}"
CLIENT_ID="${CLIENT_ID:-${ARM_CLIENT_ID:-}}"
CLIENT_SECRET="${CLIENT_SECRET:-${ARM_CLIENT_SECRET:-}}"

# Validate required parameters
if [[ -z "$SUBSCRIPTION_ID" ]]; then
    print_error "Subscription ID is required. Use -s or set ARM_SUBSCRIPTION_ID"
    exit 1
fi

if [[ -z "$TENANT_ID" ]]; then
    print_error "Tenant ID is required. Use -t or set ARM_TENANT_ID"
    exit 1
fi

if [[ -z "$CLIENT_ID" ]]; then
    print_error "Client ID is required. Use -c or set ARM_CLIENT_ID"
    exit 1
fi

if [[ -z "$CLIENT_SECRET" ]]; then
    print_error "Client Secret is required. Use -p or set ARM_CLIENT_SECRET"
    exit 1
fi

# Check if Azure CLI is installed
if ! command -v az &> /dev/null; then
    print_error "Azure CLI is not installed. Please install it first."
    exit 1
fi

# Function to check if resource group exists
check_resource_group() {
    az group show --name "$RESOURCE_GROUP_NAME" --subscription "$SUBSCRIPTION_ID" &> /dev/null
    return $?
}

# Function to check if storage account exists
check_storage_account() {
    az storage account show --name "$STORAGE_ACCOUNT_NAME" --resource-group "$RESOURCE_GROUP_NAME" --subscription "$SUBSCRIPTION_ID" &> /dev/null
    return $?
}

# Function to create resource group
create_resource_group() {
    print_info "Creating resource group: $RESOURCE_GROUP_NAME in $LOCATION"

    if check_resource_group; then
        print_warning "Resource group '$RESOURCE_GROUP_NAME' already exists"
        return 0
    fi

    az group create \
        --name "$RESOURCE_GROUP_NAME" \
        --location "$LOCATION" \
        --subscription "$SUBSCRIPTION_ID" \
        --tags Environment=prod Project=azure-migrate-vmc ManagedBy=script Owner=dc-ops \
        --output none

    print_success "Resource group '$RESOURCE_GROUP_NAME' created successfully"
}

# Function to create storage account
create_storage_account() {
    print_info "Creating storage account: $STORAGE_ACCOUNT_NAME"

    if check_storage_account; then
        print_warning "Storage account '$STORAGE_ACCOUNT_NAME' already exists"
        return 0
    fi

    # Check if storage account name is available globally
    print_info "Checking storage account name availability..."
    NAME_AVAILABLE=$(az storage account check-name \
        --name "$STORAGE_ACCOUNT_NAME" \
        --query "nameAvailable" \
        --output tsv)

    if [[ "$NAME_AVAILABLE" != "true" ]]; then
        print_error "Storage account name '$STORAGE_ACCOUNT_NAME' is not available globally."
        print_error "Please choose a different name (must be globally unique, 3-24 lowercase alphanumeric)."
        exit 1
    fi

    az storage account create \
        --name "$STORAGE_ACCOUNT_NAME" \
        --resource-group "$RESOURCE_GROUP_NAME" \
        --location "$LOCATION" \
        --sku "${STORAGE_ACCOUNT_TIER}_${STORAGE_REPLICATION}" \
        --kind StorageV2 \
        --access-tier Hot \
        --allow-blob-public-access false \
        --allow-shared-key-access false \
        --default-action Allow \
        --bypass AzureServices \
        --min-tls-version TLS1_2 \
        --subscription "$SUBSCRIPTION_ID" \
        --tags Environment=prod Project=azure-migrate-vmc ManagedBy=script Owner=dc-ops \
        --output none

    print_success "Storage account '$STORAGE_ACCOUNT_NAME' created successfully"
}

# Function to configure storage account features (versioning disabled per requirements)
configure_storage_account() {
    print_info "Configuring storage account features..."

    # Disable blob versioning and change feed per requirements
    az storage account blob-service-properties update \
        --account-name "$STORAGE_ACCOUNT_NAME" \
        --resource-group "$RESOURCE_GROUP_NAME" \
        --enable-versioning false \
        --enable-change-feed false \
        --subscription "$SUBSCRIPTION_ID" \
        --output none

    print_success "Storage account features configured (versioning disabled, change feed disabled)"
}

# Function to create storage containers using Azure AD authentication
create_storage_containers() {
    print_info "Creating storage containers using Azure AD authentication..."

    # Create migration-data container using Azure AD auth (since shared key access is disabled)
    az storage container create \
        --name "migration-data" \
        --account-name "$STORAGE_ACCOUNT_NAME" \
        --auth-mode login \
        --public-access off \
        --subscription "$SUBSCRIPTION_ID" \
        --output none

    # Create tfstate container using Azure AD auth
    az storage container create \
        --name "tfstate" \
        --account-name "$STORAGE_ACCOUNT_NAME" \
        --auth-mode login \
        --public-access off \
        --subscription "$SUBSCRIPTION_ID" \
        --output none

    print_success "Storage containers created (migration-data, tfstate)"
}

# Function to get resource information
get_resource_info() {
    print_info "Retrieving resource information..."

    # Get resource group ID
    RG_ID=$(az group show \
        --name "$RESOURCE_GROUP_NAME" \
        --subscription "$SUBSCRIPTION_ID" \
        --query "id" \
        --output tsv)

    # Get storage account ID
    STORAGE_ID=$(az storage account show \
        --name "$STORAGE_ACCOUNT_NAME" \
        --resource-group "$RESOURCE_GROUP_NAME" \
        --subscription "$SUBSCRIPTION_ID" \
        --query "id" \
        --output tsv)

    # Note: Storage account keys are not available when shared key access is disabled
    # Use Azure AD authentication instead for storage operations
    STORAGE_PRIMARY_KEY="Not available (shared key access disabled)"

    # Get storage account primary blob endpoint
    STORAGE_BLOB_ENDPOINT=$(az storage account show \
        --name "$STORAGE_ACCOUNT_NAME" \
        --resource-group "$RESOURCE_GROUP_NAME" \
        --subscription "$SUBSCRIPTION_ID" \
        --query "primaryEndpoints.blob" \
        --output tsv)

    # Get storage account primary location
    STORAGE_LOCATION=$(az storage account show \
        --name "$STORAGE_ACCOUNT_NAME" \
        --resource-group "$RESOURCE_GROUP_NAME" \
        --subscription "$SUBSCRIPTION_ID" \
        --query "primaryLocation" \
        --output tsv)
}

# Function to output results
output_results() {
    echo ""
    echo "============================================"
    echo "  Resource Creation Complete"
    echo "============================================"
    echo ""
    echo "Resource Group:"
    echo "  Name: $RESOURCE_GROUP_NAME"
    echo "  ID:   $RG_ID"
    echo "  Location: $LOCATION"
    echo ""
    echo "Storage Account:"
    echo "  Name:              $STORAGE_ACCOUNT_NAME"
    echo "  ID:                $STORAGE_ID"
    echo "  Location:          $STORAGE_LOCATION"
    echo "  Shared Key Access: Disabled"
    echo "  Blob Public Access: Disabled"
    echo "  Versioning:        Disabled"
    echo "  Change Feed:       Disabled"
    echo "  Blob Endpoint:     $STORAGE_BLOB_ENDPOINT"
    echo "  Tier:              $STORAGE_ACCOUNT_TIER"
    echo "  Replication:       $STORAGE_REPLICATION"
    echo ""
    echo "Storage Containers:"
    echo "  - migration-data (private)"
    echo "  - tfstate (private)"
    echo ""
    echo "============================================"
    echo "  Terraform Configuration Values"
    echo "============================================"
    echo ""
    echo "Add these to your terraform.tfvars:"
    echo ""
    cat << EOF
# Resource Group Configuration
resource_group_name     = "$RESOURCE_GROUP_NAME"
resource_group_location = "$LOCATION"

# Storage Account Configuration
storage_account_name                = "$STORAGE_ACCOUNT_NAME"
storage_account_tier                = "$STORAGE_ACCOUNT_TIER"
storage_account_replication_type    = "$STORAGE_REPLICATION"
EOF
    echo ""
    echo "Backend configuration for providers.tf (uncomment after running this script):"
    echo ""
    cat << EOF
  backend "azurerm" {
    resource_group_name  = "$RESOURCE_GROUP_NAME"
    storage_account_name = "$STORAGE_ACCOUNT_NAME"
    container_name       = "tfstate"
    key                  = "azure-migrate-vmc/terraform.tfstate"
  }
EOF
    echo ""
    echo "Key Vault will need these secrets (Terraform will create them):"
    echo "  - sp-client-secret"
    echo "  - recovery-vault-id (after Terraform creates Recovery Services Vault)"
    echo "  - recovery-vault-name (after Terraform creates Recovery Services Vault)"
    echo ""
    echo "Note: Storage account key is NOT available (shared key access disabled)."
    echo "      Use Azure AD authentication for storage operations."
}

# Main execution
main() {
    echo "============================================"
    echo "  Azure RG & Storage Account Creator"
    echo "============================================"
    echo ""
    print_info "Subscription: $SUBSCRIPTION_ID"
    print_info "Resource Group: $RESOURCE_GROUP_NAME"
    print_info "Location: $LOCATION"
    print_info "Storage Account: $STORAGE_ACCOUNT_NAME"
    echo ""

    # Login with Service Principal
    print_info "Authenticating with Service Principal..."
    az login --service-principal \
        -u "$CLIENT_ID" \
        -p "$CLIENT_SECRET" \
        --tenant "$TENANT_ID" \
        --output none

    # Set subscription
    az account set --subscription "$SUBSCRIPTION_ID"

    print_success "Authentication successful"
    echo ""

    # Create resources
    create_resource_group
    create_storage_account
    configure_storage_account
    create_storage_containers
    get_resource_info
    output_results

    print_success "All resources created successfully!"
}

# Run main function
main "$@"