import { afterEach, describe, expect, it } from "bun:test";
import {
  InMemoryRelayRoomPort,
  signValidRelayToken,
  TEST_FAMILY_ID,
} from "../../testing/test-relay-dependencies";
import { startTestServer } from "../../testing/test-server";
import type { TestServerHandle } from "../../testing/test-server";

class ThrowingRelayRoomPort extends InMemoryRelayRoomPort {
  override async broadcastToRoom(): Promise<void> {
    throw new Error("Azure RestError: Forbidden - secret-internal-detail");
  }
}

const WEBHOOK_PATH = "/webhooks/web-pubsub";

// The "ce-" prefix is the CloudEvents HTTP binary-mode binding (CNCF spec,
// https://cloudevents.io/) -- the wire format Azure Web PubSub's
// event-handler webhook uses to deliver connect/message/disconnect
// notifications. ce-type, ce-hub, and ce-connectionid are real header names
// from that spec/Azure's extension to it, not placeholders invented here.
function cloudEventHeaders(
  type: string,
  connectionId: string,
  extra: Record<string, string> = {},
) {
  return {
    "ce-type": type,
    "ce-connectionid": connectionId,
    "ce-hub": "sync",
    "content-type": "application/json",
    ...extra,
  };
}

describe("webPubSubController (real server, real HTTP)", () => {
  let handle: TestServerHandle;

  afterEach(async () => {
    await handle.stop();
  });

  it("responds to the CloudEvents abuse-protection preflight", async () => {
    handle = await startTestServer();

    const response = await handle.client(WEBHOOK_PATH, {
      method: "OPTIONS",
      headers: { "webhook-request-origin": "webpubsub.azure.com" },
    });

    expect(response.status).toBe(200);
    expect(response.headers.get("webhook-allowed-origin")).toBe("*");
  });

  it("rejects a preflight with no webhook-request-origin header", async () => {
    handle = await startTestServer();

    const response = await handle.client(WEBHOOK_PATH, { method: "OPTIONS" });

    expect(response.status).toBe(400);
  });

  it("accepts a connect event unconditionally (familyId isn't known yet)", async () => {
    handle = await startTestServer();

    const response = await handle.client(WEBHOOK_PATH, {
      method: "POST",
      headers: cloudEventHeaders("azure.webpubsub.sys.connect", "conn-1"),
      body: "{}",
    });

    expect(response.status).toBe(200);
  });

  it("no-ops a connected event", async () => {
    handle = await startTestServer();

    const response = await handle.client(WEBHOOK_PATH, {
      method: "POST",
      headers: cloudEventHeaders("azure.webpubsub.sys.connected", "conn-1"),
      body: "{}",
    });

    expect(response.status).toBe(200);
  });

  it("no-ops a disconnected event", async () => {
    handle = await startTestServer();

    const response = await handle.client(WEBHOOK_PATH, {
      method: "POST",
      headers: cloudEventHeaders("azure.webpubsub.sys.disconnected", "conn-1"),
      body: "{}",
    });

    expect(response.status).toBe(200);
  });

  it("joins the room and sends auth_ok for a valid auth message, with an empty webhook response body", async () => {
    const room = new InMemoryRelayRoomPort();
    handle = await startTestServer({ room });
    const token = await signValidRelayToken();

    const response = await handle.client(WEBHOOK_PATH, {
      method: "POST",
      headers: cloudEventHeaders("azure.webpubsub.user.message", "conn-1"),
      body: JSON.stringify({
        type: "auth",
        payload: JSON.stringify({ token }),
        timestamp: "2026-01-01T00:00:00.000Z",
      }),
    });

    expect(response.status).toBe(200);
    expect(await response.text()).toBe("");
    expect(await room.isConnectionInRoom("conn-1", TEST_FAMILY_ID)).toBe(true);
    expect(room.sentToConnection).toHaveLength(1);
    expect(room.sentToConnection[0]?.envelope.type).toBe("auth_ok");
  });

  it("closes the connection for an invalid token, leaking nothing in the webhook response", async () => {
    const room = new InMemoryRelayRoomPort();
    handle = await startTestServer({ room });

    const response = await handle.client(WEBHOOK_PATH, {
      method: "POST",
      headers: cloudEventHeaders("azure.webpubsub.user.message", "conn-1"),
      body: JSON.stringify({
        type: "auth",
        payload: JSON.stringify({ token: "not-a-valid-token" }),
        timestamp: "2026-01-01T00:00:00.000Z",
      }),
    });

    expect(response.status).toBe(200);
    expect(await response.text()).toBe("");
    expect(room.closed).toEqual(["conn-1"]);
  });

  it("forwards a publish envelope to every other connection already in the room", async () => {
    const room = new InMemoryRelayRoomPort();
    await room.joinRoom("conn-1", TEST_FAMILY_ID);
    handle = await startTestServer({ room });

    const envelope = {
      type: "publish",
      payload: '{"todoItems":[]}',
      timestamp: "2026-01-01T00:00:00.000Z",
    };
    const response = await handle.client(WEBHOOK_PATH, {
      method: "POST",
      headers: cloudEventHeaders("azure.webpubsub.user.message", "conn-1"),
      body: JSON.stringify(envelope),
    });

    expect(response.status).toBe(200);
    expect(room.broadcasts).toEqual([
      { familyId: TEST_FAMILY_ID, excludeConnectionId: "conn-1", envelope },
    ]);
  });

  it("closes the connection for a non-auth message from a connection that never authed", async () => {
    const room = new InMemoryRelayRoomPort();
    handle = await startTestServer({ room });

    const response = await handle.client(WEBHOOK_PATH, {
      method: "POST",
      headers: cloudEventHeaders("azure.webpubsub.user.message", "conn-1"),
      body: JSON.stringify({
        type: "publish",
        payload: "{}",
        timestamp: "2026-01-01T00:00:00.000Z",
      }),
    });

    expect(response.status).toBe(200);
    expect(room.closed).toEqual(["conn-1"]);
    expect(room.broadcasts).toHaveLength(0);
  });

  it("never leaks an internal error's message when the room adapter throws", async () => {
    const room = new ThrowingRelayRoomPort();
    await room.joinRoom("conn-1", TEST_FAMILY_ID);
    handle = await startTestServer({ room });

    const response = await handle.client(WEBHOOK_PATH, {
      method: "POST",
      headers: cloudEventHeaders("azure.webpubsub.user.message", "conn-1"),
      body: JSON.stringify({
        type: "publish",
        payload: "{}",
        timestamp: "2026-01-01T00:00:00.000Z",
      }),
    });

    expect(response.status).toBe(500);
    expect(await response.text()).toBe("");
  });

  it("returns 400 when ce-type is missing", async () => {
    handle = await startTestServer();

    const response = await handle.client(WEBHOOK_PATH, {
      method: "POST",
      headers: { "ce-connectionid": "conn-1", "content-type": "application/json" },
      body: "{}",
    });

    expect(response.status).toBe(400);
  });

  it("ignores a malformed envelope body without crashing", async () => {
    const room = new InMemoryRelayRoomPort();
    handle = await startTestServer({ room });

    const response = await handle.client(WEBHOOK_PATH, {
      method: "POST",
      headers: cloudEventHeaders("azure.webpubsub.user.message", "conn-1"),
      body: "not json",
    });

    expect(response.status).toBe(200);
    expect(room.closed).toHaveLength(0);
    expect(room.broadcasts).toHaveLength(0);
  });
});
