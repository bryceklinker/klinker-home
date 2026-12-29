import { describe, expect, it } from "bun:test";
import { promiseOf } from "@family-sync/infra-shared/testing";
import { buildComputeFixture } from "./testing/fixtures";
import { createWebPubSubDiagnostics, createWebPubSubService } from "./web-pub-sub";

describe("createWebPubSubService", () => {
  it("provisions the always-free Free (F1) SKU", async () => {
    const { recorded, computeNamer, resourceGroup } = await buildComputeFixture("dev");
    const { service } = createWebPubSubService(
      computeNamer,
      resourceGroup.name,
      resourceGroup.location,
      "family-sync-dev",
    );
    await promiseOf(service.id);

    const wps = recorded.find((r) => r.type === "azure-native:webpubsub:WebPubSub");
    expect(wps?.inputs.sku).toEqual({ name: "Free_F1", tier: "Free", capacity: 1 });
    expect(wps?.name).toBe("wps-familysync-dev");
  });
});

describe("createWebPubSubDiagnostics", () => {
  it("enables only ConnectivityLogs and metrics -- never a content-capturing category", async () => {
    const { recorded, computeNamer, resourceGroup } = await buildComputeFixture("dev");
    const { service } = createWebPubSubService(
      computeNamer,
      resourceGroup.name,
      resourceGroup.location,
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
