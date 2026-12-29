import { describe, expect, it } from "bun:test";
import { promiseOf } from "@family-sync/infra-shared/testing";
import { createLogAnalytics } from "./log-analytics";
import { buildStorageFixture } from "./testing/fixtures";

describe("createLogAnalytics", () => {
  it("sets retentionInDays explicitly, rather than leaving the provider default", async () => {
    const { recorded, namer, resourceGroup, location } = await buildStorageFixture("dev");
    const { workspace } = createLogAnalytics(namer, resourceGroup, location);
    await promiseOf(workspace.id);

    const ws = recorded.find(
      (r) => r.type === "azure-native:operationalinsights:Workspace",
    );
    expect(ws?.inputs.retentionInDays).toBe(30);
    expect(ws?.name).toBe("log-familysync-dev");
  });

  it("puts verbose/debug logs in a separate Basic-plan table", async () => {
    const { recorded, namer, resourceGroup, location } = await buildStorageFixture("dev");
    const { verboseLogsTable } = createLogAnalytics(namer, resourceGroup, location);
    await promiseOf(verboseLogsTable.id);

    const table = recorded.find(
      (r) => r.type === "azure-native:operationalinsights:Table",
    );
    expect(table?.inputs.plan).toBe("Basic");
  });
});
