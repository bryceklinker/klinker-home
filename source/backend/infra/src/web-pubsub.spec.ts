import { describe, expect, it } from "bun:test";
import { buildBaseFixture } from "./testing/fixtures";
import { promiseOf } from "./testing/pulumi-mocks";
import { createWebPubSubDiagnostics, createWebPubSubService } from "./web-pubsub";

describe("createWebPubSubService", () => {
  it("provisions the always-free Free (F1) SKU", async () => {
    const { recorded, resourceGroup } = await buildBaseFixture("dev");
    const { service } = createWebPubSubService(
      "dev",
      resourceGroup,
      "eastus2",
      "family-sync-dev",
    );
    await promiseOf(service.id);

    const wps = recorded.find((r) => r.type === "azure-native:webpubsub:WebPubSub");
    expect(wps?.inputs.sku).toEqual({ name: "Free_F1", tier: "Free", capacity: 1 });
  });
});

describe("createWebPubSubDiagnostics", () => {
  it("enables only ConnectivityLogs and metrics -- never a content-capturing category", async () => {
    const { recorded, resourceGroup } = await buildBaseFixture("dev");
    const { service } = createWebPubSubService(
      "dev",
      resourceGroup,
      "eastus2",
      "family-sync-dev",
    );
    const diagnostics = createWebPubSubDiagnostics(service, "mock-workspace-id");
    await promiseOf(diagnostics.id);

    const setting = recorded.find(
      (r) => r.type === "azure-native:monitor:DiagnosticSetting",
    );
    const logs = setting?.inputs.logs as { category: string; enabled: boolean }[];
    const metrics = setting?.inputs.metrics as { category: string; enabled: boolean }[];

    expect(logs).toHaveLength(1);
    expect(logs[0]).toEqual({ category: "ConnectivityLogs", enabled: true });
    expect(metrics).toHaveLength(1);
    expect(metrics[0]?.enabled).toBe(true);
  });
});
