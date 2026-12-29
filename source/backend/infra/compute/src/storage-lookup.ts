import * as pulumi from "@pulumi/pulumi";
import * as keyvault from "@pulumi/azure-native/keyvault";
import * as operationalinsights from "@pulumi/azure-native/operationalinsights";
import * as resources from "@pulumi/azure-native/resources";
import { ResourceNamer } from "@family-sync/infra-shared";

export interface ResourceGroupLookup {
  readonly name: string;
  readonly location: pulumi.Output<string>;
}

export interface KeyVaultLookup {
  readonly id: pulumi.Output<string>;
  readonly vaultUri: pulumi.Output<string>;
}

export interface LogAnalyticsLookup {
  readonly id: pulumi.Output<string>;
  readonly customerId: pulumi.Output<string>;
  readonly sharedKey: pulumi.Output<string>;
}

// storage never hands compute a resource/output reference -- every lookup
// here resolves a name computed independently by the same ResourceNamer
// against real Azure state, so compute has no dependency on storage's
// Pulumi backend (infrastructure-design.md's "Crossing the
// storage/compute boundary").

export function lookupResourceGroup(storageNamer: ResourceNamer): ResourceGroupLookup {
  const resourceGroupName = storageNamer.name("resource-group");
  const group = resources.getResourceGroupOutput({ resourceGroupName });
  return { name: resourceGroupName, location: group.location };
}

export function lookupKeyVault(
  storageNamer: ResourceNamer,
  resourceGroupName: string,
): KeyVaultLookup {
  const vault = keyvault.getVaultOutput({
    vaultName: storageNamer.name("key-vault"),
    resourceGroupName,
  });
  return { id: vault.id, vaultUri: vault.properties.apply((p) => p.vaultUri) };
}

export function lookupLogAnalyticsWorkspace(
  storageNamer: ResourceNamer,
  resourceGroupName: string,
): LogAnalyticsLookup {
  const workspaceName = storageNamer.name("log-analytics-workspace");
  const workspace = operationalinsights.getWorkspaceOutput({
    workspaceName,
    resourceGroupName,
  });
  const sharedKeys = operationalinsights.getWorkspaceSharedKeysOutput({
    workspaceName,
    resourceGroupName,
  });
  return {
    id: workspace.id,
    customerId: workspace.customerId,
    sharedKey: sharedKeys.apply((k) => k.primarySharedKey ?? ""),
  };
}
