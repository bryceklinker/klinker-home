import { describe, expect, it } from "bun:test";
import { createLogAnalytics } from "./log-analytics";
import { setupPulumiMocks, promiseOf } from "./testing/pulumi-mocks";
import { createResourceGroup } from "./resource-group";

describe("createLogAnalytics", () => {
  it("sets retentionInDays explicitly, rather than leaving the provider default", async () => {
    const recorded = await setupPulumiMocks("dev");
    const resourceGroup = createResourceGroup("dev", "eastus2");
    const { workspace } = createLogAnalytics("dev", resourceGroup, "eastus2");
    await promiseOf(workspace.id);

    const ws = recorded.find(
      (r) => r.type === "azure-native:operationalinsights:Workspace",
    );
    expect(ws?.inputs.retentionInDays).toBe(30);
  });

  it("puts verbose/debug logs in a separate Basic-plan table", async () => {
    const recorded = await setupPulumiMocks("dev");
    const resourceGroup = createResourceGroup("dev", "eastus2");
    const { verboseLogsTable } = createLogAnalytics("dev", resourceGroup, "eastus2");
    await promiseOf(verboseLogsTable.id);

    const table = recorded.find(
      (r) => r.type === "azure-native:operationalinsights:Table",
    );
    expect(table?.inputs.plan).toBe("Basic");
  });
});
