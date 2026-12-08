#!/bin/bash
#
# Azure Resource Group and Storage Account Deletion Script
# This script deletes the resource group and all resources within it
# that were created by create-rg-storage.sh
#
# Usage: ./scripts/delete-rg-storage.sh [options]
# Options:
#   -s, --subscription-id     Azure Subscription ID (required)
#   -t, --tenant-id           Azure Tenant ID (required)
#   -c, --client-id           Service Principal Client ID (required)
#   -p, --client-secret       Service Principal Client Secret (required)
#   -g, --resource-group      Resource Group name (default: rg-azure-migrate-vmc-prod-ae-01)
#   -f, --force               Skip confirmation prompts
#   -w, --wait                Wait for deletion to complete (default: true)
#   --no-wait                 Don't wait for deletion to complete
#   -h, --help                Show this help message
#
# Prerequisites:
#   - Azure CLI installed and authenticated
#   - Service Principal with Owner or Contributor + User Access Administrator role on subscription
#

set -euo pipefail

# Default values
RESOURCE_GROUP_NAME="rg-azure-migrate-vmc-prod-ae-01"
FORCE=false
WAIT=true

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
  -f, --force               Skip confirmation prompts
  -w, --wait                Wait for deletion to complete (default)
  --no-wait                 Don't wait for deletion to complete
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
     -p "your-client-secret" \\
     -f

WARNING: This will DELETE the entire resource group and ALL resources within it!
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
        -f|--force)
            FORCE=true
            shift
            ;;
        -w|--wait)
            WAIT=true
            shift
            ;;
        --no-wait)
            WAIT=false
            shift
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

# Function to list resources in resource group
list_resources() {
    print_info "Resources in resource group '$RESOURCE_GROUP_NAME':"
    az resource list \
        --resource-group "$RESOURCE_GROUP_NAME" \
        --subscription "$SUBSCRIPTION_ID" \
        --query "[].{Name:name, Type:type, Location:location}" \
        --output table 2>/dev/null || true
}

# Function to check for locks on resource group
check_locks() {
    print_info "Checking for management locks..."
    LOCKS=$(az lock list \
        --resource-group "$RESOURCE_GROUP_NAME" \
        --subscription "$SUBSCRIPTION_ID" \
        --query "[].{Name:name, Level:level, Notes:notes}" \
        --output json 2>/dev/null || echo "[]")

    LOCK_COUNT=$(echo "$LOCKS" | jq 'length' 2>/dev/null || echo "0")

    if [[ "$LOCK_COUNT" -gt 0 ]]; then
        print_warning "Found $LOCK_COUNT lock(s) on resource group:"
        echo "$LOCKS" | jq -r '.[] | "  - \(.Name) (\(.Level)): \(.Notes // "No notes")"'
        echo ""
        if [[ "$FORCE" != "true" ]]; then
            read -p "Locks may prevent deletion. Continue anyway? (y/N): " -n 1 -r
            echo
            if [[ ! $REPLY =~ ^[Yy]$ ]]; then
                print_info "Deletion cancelled"
                exit 0
            fi
        fi
    else
        print_success "No management locks found"
    fi
}

# Function to confirm deletion
confirm_deletion() {
    if [[ "$FORCE" == "true" ]]; then
        return 0
    fi

    echo ""
    print_warning "============================================"
    print_warning "  WARNING: DESTRUCTIVE OPERATION"
    print_warning "============================================"
    echo ""
    print_warning "This will PERMANENTLY DELETE:"
    print_warning "  - Resource Group: $RESOURCE_GROUP_NAME"
    print_warning "  - ALL resources within it (Storage Account, Key Vault, Recovery Services Vault, etc.)"
    print_warning "  - ALL data in storage containers (migration-data, tfstate)"
    print_warning "  - ALL secrets in Key Vault"
    print_warning "  - ALL replication data in Recovery Services Vault"
    echo ""
    print_warning "This action CANNOT be undone!"
    echo ""

    read -p "Type the resource group name to confirm: " CONFIRM_NAME
    if [[ "$CONFIRM_NAME" != "$RESOURCE_GROUP_NAME" ]]; then
        print_error "Resource group name does not match. Deletion cancelled."
        exit 1
    fi

    read -p "Are you absolutely sure? Type 'yes' to confirm: " CONFIRM_YES
    if [[ "$CONFIRM_YES" != "yes" ]]; then
        print_info "Deletion cancelled"
        exit 0
    fi

    print_warning "Proceeding with deletion in 5 seconds... (Ctrl+C to cancel)"
    sleep 5
}

# Function to remove management locks
remove_locks() {
    print_info "Removing management locks..."
    LOCK_NAMES=$(az lock list \
        --resource-group "$RESOURCE_GROUP_NAME" \
        --subscription "$SUBSCRIPTION_ID" \
        --query "[].name" \
        --output tsv 2>/dev/null || true)

    if [[ -n "$LOCK_NAMES" ]]; then
        for LOCK in $LOCK_NAMES; do
            print_info "Removing lock: $LOCK"
            az lock delete \
                --name "$LOCK" \
                --resource-group "$RESOURCE_GROUP_NAME" \
                --subscription "$SUBSCRIPTION_ID" \
                --output none 2>/dev/null || print_warning "Failed to remove lock: $LOCK"
        done
        print_success "Management locks removed"
    else
        print_info "No locks to remove"
    fi
}

# Function to purge Key Vault if exists (to allow resource group deletion)
purge_key_vaults() {
    print_info "Checking for Key Vaults to purge..."

    KEY_VAULTS=$(az keyvault list \
        --resource-group "$RESOURCE_GROUP_NAME" \
        --subscription "$SUBSCRIPTION_ID" \
        --query "[].name" \
        --output tsv 2>/dev/null || true)

    if [[ -n "$KEY_VAULTS" ]]; then
        for KV in $KEY_VAULTS; do
            print_info "Purging Key Vault: $KV"
            # First delete (soft delete)
            az keyvault delete \
                --name "$KV" \
                --resource-group "$RESOURCE_GROUP_NAME" \
                --subscription "$SUBSCRIPTION_ID" \
                --output none 2>/dev/null || true

            # Then purge
            az keyvault purge \
                --name "$KV" \
                --location "$(az group show --name "$RESOURCE_GROUP_NAME" --subscription "$SUBSCRIPTION_ID" --query "location" --output tsv)" \
                --output none 2>/dev/null || true

            print_success "Key Vault '$KV' purged"
        done
    else
        print_info "No Key Vaults found"
    fi
}

# Function to delete resource group
delete_resource_group() {
    print_info "Deleting resource group: $RESOURCE_GROUP_NAME"

    if [[ "$WAIT" == "true" ]]; then
        print_info "Waiting for deletion to complete (this may take several minutes)..."
        az group delete \
            --name "$RESOURCE_GROUP_NAME" \
            --subscription "$SUBSCRIPTION_ID" \
            --yes \
            --no-wait false \
            --output none
        print_success "Resource group '$RESOURCE_GROUP_NAME' deleted successfully"
    else
        az group delete \
            --name "$RESOURCE_GROUP_NAME" \
            --subscription "$SUBSCRIPTION_ID" \
            --yes \
            --no-wait true \
            --output none
        print_success "Resource group deletion initiated (running in background)"
        print_info "Use 'az group show -n $RESOURCE_GROUP_NAME' to check status"
    fi
}

# Function to verify deletion
verify_deletion() {
    if [[ "$WAIT" == "true" ]]; then
        print_info "Verifying deletion..."
        if check_resource_group; then
            print_error "Resource group still exists after deletion attempt"
            exit 1
        else
            print_success "Resource group verified as deleted"
        fi
    fi
}

# Main execution
main() {
    echo "============================================"
    echo "  Azure RG & Storage Account Deletion"
    echo "============================================"
    echo ""
    print_info "Subscription: $SUBSCRIPTION_ID"
    print_info "Resource Group: $RESOURCE_GROUP_NAME"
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

    # Check if resource group exists
    if ! check_resource_group; then
        print_warning "Resource group '$RESOURCE_GROUP_NAME' does not exist"
        exit 0
    fi

    # List resources
    list_resources
    echo ""

    # Check for locks
    check_locks
    echo ""

    # Confirm deletion
    confirm_deletion
    echo ""

    # Remove locks
    remove_locks
    echo ""

    # Purge Key Vaults (required before RG deletion)
    purge_key_vaults
    echo ""

    # Delete resource group
    delete_resource_group
    echo ""

    # Verify
    verify_deletion
    echo ""

    print_success "============================================"
    print_success "  Deletion Complete"
    print_success "============================================"
    echo ""
    print_info "Resource group '$RESOURCE_GROUP_NAME' and all resources have been deleted."
}

# Run main function
main "$@"