import * as pulumi from "@pulumi/pulumi";
import { setupPulumiMocks } from "@family-sync/infra-shared/testing";
import { ResourceNamer } from "@family-sync/infra-shared";
import { createResourceGroup } from "../resource-group";

const LOCATION = "eastus2";

export async function buildStorageFixture(stack: string) {
  const recorded = await setupPulumiMocks(stack, {}, "family-sync-infra-storage");
  const namer = new ResourceNamer(stack, "storage");
  const resourceGroup = createResourceGroup(namer, LOCATION);
  return {
    recorded,
    namer,
    resourceGroup,
    location: LOCATION,
    tenantId: pulumi.output("mock-tenant-id"),
  };
}
