#!/usr/bin/env bash
# Idempotent Azure CLI bootstrap of the Pulumi self-managed state backend
# (resource group + storage account + blob container) -- issue #11. Safe to
# re-run: every `az ... create` call below is a no-op if the resource
# already exists, so a deleted/recreated state storage account heals itself
# on the next run rather than needing a human to notice and re-run a
# one-off step.
set -euo pipefail

usage() {
  echo "usage: STACK=<dev|prod> scripts/bootstrap-pulumi-state.sh" >&2
  echo "  env overrides: RESOURCE_GROUP, STORAGE_ACCOUNT, CONTAINER_NAME, LOCATION" >&2
  exit 2
}

STACK="${STACK:-}"
[[ -n "$STACK" ]] || usage

# Storage account names must be globally unique, lowercase alphanumeric,
# 3-24 chars -- stfspulumi<stack> stays well under that per stack name.
RESOURCE_GROUP="${RESOURCE_GROUP:-rg-familysync-pulumi-state-${STACK}}"
STORAGE_ACCOUNT="${STORAGE_ACCOUNT:-stfspulumi${STACK}}"
CONTAINER_NAME="${CONTAINER_NAME:-pulumi-state}"
LOCATION="${LOCATION:-eastus2}"

echo "Bootstrapping Pulumi state backend for stack '${STACK}':"
echo "  resource group:  ${RESOURCE_GROUP}"
echo "  storage account: ${STORAGE_ACCOUNT}"
echo "  container:       ${CONTAINER_NAME}"
echo "  location:        ${LOCATION}"

az group create \
  --name "$RESOURCE_GROUP" \
  --location "$LOCATION" \
  --output none
echo "Resource group '${RESOURCE_GROUP}' present."

az storage account create \
  --name "$STORAGE_ACCOUNT" \
  --resource-group "$RESOURCE_GROUP" \
  --location "$LOCATION" \
  --sku Standard_LRS \
  --kind StorageV2 \
  --min-tls-version TLS1_2 \
  --allow-blob-public-access false \
  --output none
echo "Storage account '${STORAGE_ACCOUNT}' present."

# --auth-mode login: the OIDC-federated identity's own RBAC role (Storage
# Blob Data Contributor or equivalent), never a storage account key.
az storage container create \
  --name "$CONTAINER_NAME" \
  --account-name "$STORAGE_ACCOUNT" \
  --auth-mode login \
  --output none
echo "Blob container '${CONTAINER_NAME}' present."

echo "Pulumi state backend ready: azblob://${CONTAINER_NAME} (account ${STORAGE_ACCOUNT})"
