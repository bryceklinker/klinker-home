import { describe, expect, it } from "bun:test";
import { createRelayDependencies } from "./create-relay-dependencies";
import { StaticSigningKeyProvider } from "../adapters/static-signing-key-provider";
import { WebPubSubRoomAdapter } from "../adapters/web-pub-sub-room-adapter";

describe("createRelayDependencies", () => {
  it("wires the real adapters and config from already-validated settings", () => {
    const deps = createRelayDependencies({
      familyId: "family-1",
      relayTokenSigningKey: "relay-signing-key-material",
      webPubSubConnectionString:
        "Endpoint=https://test.webpubsub.azure.com;AccessKey=test-access-key;",
      webPubSubHubName: "sync",
    });

    expect(deps.room).toBeInstanceOf(WebPubSubRoomAdapter);
    expect(deps.signingKeyProvider).toBeInstanceOf(StaticSigningKeyProvider);
    expect(deps.familyId).toBe("family-1");
  });
});
