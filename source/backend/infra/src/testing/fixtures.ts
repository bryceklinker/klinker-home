import * as pulumi from "@pulumi/pulumi";
import { createManagedEnvironment } from "../container-apps";
import type { InfraSettings } from "../config";
import { createKeyVault } from "../key-vault";
import { createLogAnalytics } from "../log-analytics";
import { createResourceGroup } from "../resource-group";
import { setupPulumiMocks } from "./pulumi-mocks";

const LOCATION = "eastus2";

export function buildTestSettings(overrides: Partial<InfraSettings> = {}): InfraSettings {
  return {
    stack: "dev",
    location: LOCATION,
    appleAudience: "test.apple.audience",
    familyId: "family-sync-test",
    imageRepository: "example/repo",
    apiImageTag: "test",
    relayImageTag: "test",
    ghcrPullUsername: "example",
    ghcrPullToken: pulumi.output("mock-ghcr-token"),
    allowTestAuthRequested: false,
    budgetAmountUsd: 5,
    budgetAlertEmails: ["admin@example.com"],
    ...overrides,
  };
}

/**
 * Replays the same resource-composition order index.ts uses (resource
 * group -> log analytics -> key vault -> environment) under Pulumi's mock
 * engine, so each resource-level spec test can build on real resource
 * declarations instead of hand-rolled stand-ins.
 */
export async function buildBaseFixture(
  stack: string,
  config: Record<string, string> = {},
) {
  const recorded = await setupPulumiMocks(stack, config);
  const resourceGroup = createResourceGroup(stack, LOCATION);
  const logAnalytics = createLogAnalytics(stack, resourceGroup, LOCATION);
  const keyVault = createKeyVault(
    stack,
    resourceGroup,
    LOCATION,
    pulumi.output("mock-tenant-id"),
  );
  const environment = createManagedEnvironment(
    stack,
    resourceGroup,
    LOCATION,
    logAnalytics,
  );
  return { recorded, resourceGroup, logAnalytics, keyVault, environment };
}
