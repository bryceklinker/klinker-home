import * as pulumi from "@pulumi/pulumi";
import { ResourceNamer } from "@family-sync/infra-shared";
import { setupPulumiMocks } from "@family-sync/infra-shared/testing";
import { createManagedEnvironment } from "../container-apps-environment";
import type { ComputeSettings } from "../config";
import {
  lookupKeyVault,
  lookupLogAnalyticsWorkspace,
  lookupResourceGroup,
} from "../storage-lookup";

export function buildTestSettings(
  overrides: Partial<ComputeSettings> = {},
): ComputeSettings {
  return {
    stack: "dev",
    appleAudience: "test.apple.audience",
    familyId: "family-sync-test",
    imageRepository: "example/repo",
    apiImageTag: "test",
    relayImageTag: "test",
    ghcrPullUsername: "example",
    ghcrPullToken: pulumi.output("mock-ghcr-token"),
    allowTestAuthRequested: false,
    ...overrides,
  };
}

export async function buildComputeFixture(stack: string) {
  const recorded = await setupPulumiMocks(stack, {}, "family-sync-infra-compute");
  const computeNamer = new ResourceNamer(stack, "compute");
  const storageNamer = new ResourceNamer(stack, "storage");
  const resourceGroup = lookupResourceGroup(storageNamer);
  const keyVault = lookupKeyVault(storageNamer, resourceGroup.name);
  const logAnalytics = lookupLogAnalyticsWorkspace(storageNamer, resourceGroup.name);
  const environment = createManagedEnvironment(
    computeNamer,
    resourceGroup.name,
    resourceGroup.location,
    logAnalytics,
  );
  return {
    recorded,
    computeNamer,
    storageNamer,
    resourceGroup,
    keyVault,
    logAnalytics,
    environment,
  };
}
