import { describe, expect, it } from "bun:test";
import { ResourceNamer } from "./resource-namer";

describe("ResourceNamer (storage layer)", () => {
  const namer = new ResourceNamer("dev", "storage");

  it.each([
    ["resource-group", "rg-familysync-dev"],
    ["key-vault", "kv-familysync-dev"],
    ["log-analytics-workspace", "log-familysync-dev"],
    ["budget", "budget-familysync-dev"],
  ] as const)("names %s as %s", (kind, expected) => {
    expect(namer.name(kind)).toBe(expected);
  });

  it("refuses to name a compute-layer resource kind", () => {
    expect(() => namer.name("web-pubsub")).toThrow(/compute/i);
  });
});

describe("ResourceNamer (compute layer)", () => {
  const namer = new ResourceNamer("prod", "compute");

  it.each([
    ["web-pubsub", "wps-familysync-prod"],
    ["container-apps-environment", "cae-familysync-prod"],
    ["container-app-api", "ca-familysync-api-prod"],
    ["container-app-relay", "ca-familysync-relay-prod"],
  ] as const)("names %s as %s", (kind, expected) => {
    expect(namer.name(kind)).toBe(expected);
  });

  it("refuses to name a storage-layer resource kind", () => {
    expect(() => namer.name("key-vault")).toThrow(/storage/i);
  });
});
