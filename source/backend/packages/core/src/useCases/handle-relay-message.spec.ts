import { describe, expect, it } from "bun:test";
import { SignJWT } from "jose";
import { handleRelayMessage } from "./handle-relay-message";
import type { RelayMessageDependencies, RelayMessageInput } from "./handle-relay-message";
import type { RelayEnvelope, RelayRoomPort } from "../ports/relay-room-port";
import type { SigningKeyProvider } from "../ports/signing-key-provider";

const FAMILY_ID = "family-1";
const SIGNING_KEY = new TextEncoder().encode("relay-signing-key-material");
const NOW = new Date("2026-01-01T00:00:00.000Z");

class FakeRelayRoomPort implements RelayRoomPort {
  readonly rooms = new Map<string, Set<string>>();
  readonly sentToConnection: { connectionId: string; envelope: RelayEnvelope }[] = [];
  readonly broadcasts: {
    familyId: string;
    excludeConnectionId: string;
    envelope: RelayEnvelope;
  }[] = [];
  readonly closed: string[] = [];

  async isConnectionInRoom(connectionId: string, familyId: string): Promise<boolean> {
    return this.rooms.get(familyId)?.has(connectionId) ?? false;
  }

  async joinRoom(connectionId: string, familyId: string): Promise<void> {
    const members = this.rooms.get(familyId) ?? new Set<string>();
    members.add(connectionId);
    this.rooms.set(familyId, members);
  }

  async sendToConnection(connectionId: string, envelope: RelayEnvelope): Promise<void> {
    this.sentToConnection.push({ connectionId, envelope });
  }

  async broadcastToRoom(
    familyId: string,
    excludeConnectionId: string,
    envelope: RelayEnvelope,
  ): Promise<void> {
    this.broadcasts.push({ familyId, excludeConnectionId, envelope });
  }

  async closeConnection(connectionId: string): Promise<void> {
    this.closed.push(connectionId);
  }
}

function buildDeps(
  room: RelayRoomPort = new FakeRelayRoomPort(),
): RelayMessageDependencies {
  const signingKeyProvider: SigningKeyProvider = {
    getSigningKey: async () => SIGNING_KEY,
  };
  return { room, signingKeyProvider, familyId: FAMILY_ID, clock: () => NOW };
}

async function signValidRelayToken(
  overrides: Record<string, unknown> = {},
): Promise<string> {
  return new SignJWT({
    sub: "apple-sub-123",
    familyId: FAMILY_ID,
    exp: Math.floor(NOW.getTime() / 1000) + 3600,
    ...overrides,
  })
    .setProtectedHeader({ alg: "HS256" })
    .sign(SIGNING_KEY);
}

function authEnvelope(token: string): RelayEnvelope {
  return {
    type: "auth",
    payload: JSON.stringify({ token }),
    timestamp: NOW.toISOString(),
  };
}

describe("handleRelayMessage", () => {
  describe("auth envelopes", () => {
    it("joins the room and replies auth_ok for a valid relay token", async () => {
      const room = new FakeRelayRoomPort();
      const deps = buildDeps(room);
      const token = await signValidRelayToken();
      const input: RelayMessageInput = {
        connectionId: "conn-1",
        envelope: authEnvelope(token),
      };

      await handleRelayMessage(deps, input);

      expect(await room.isConnectionInRoom("conn-1", FAMILY_ID)).toBe(true);
      expect(room.sentToConnection).toHaveLength(1);
      expect(room.sentToConnection[0]?.connectionId).toBe("conn-1");
      expect(room.sentToConnection[0]?.envelope.type).toBe("auth_ok");
      expect(room.closed).toHaveLength(0);
    });

    it("closes the connection with no payload for an expired token", async () => {
      const room = new FakeRelayRoomPort();
      const deps = buildDeps(room);
      const token = await signValidRelayToken({
        exp: Math.floor(NOW.getTime() / 1000) - 1,
      });
      const input: RelayMessageInput = {
        connectionId: "conn-1",
        envelope: authEnvelope(token),
      };

      await handleRelayMessage(deps, input);

      expect(room.closed).toEqual(["conn-1"]);
      expect(room.sentToConnection).toHaveLength(0);
      expect(await room.isConnectionInRoom("conn-1", FAMILY_ID)).toBe(false);
    });

    it("closes the connection for a token signed with a different key", async () => {
      const room = new FakeRelayRoomPort();
      const deps = buildDeps(room);
      const wrongKey = new TextEncoder().encode("a-different-key-material");
      const token = await new SignJWT({
        sub: "apple-sub-123",
        familyId: FAMILY_ID,
        exp: Math.floor(NOW.getTime() / 1000) + 3600,
      })
        .setProtectedHeader({ alg: "HS256" })
        .sign(wrongKey);

      await handleRelayMessage(deps, {
        connectionId: "conn-1",
        envelope: authEnvelope(token),
      });

      expect(room.closed).toEqual(["conn-1"]);
    });

    it("closes the connection for a validly signed token whose familyId doesn't match this deployment's configured family", async () => {
      const room = new FakeRelayRoomPort();
      const deps = buildDeps(room);
      const token = await signValidRelayToken({ familyId: "some-other-family" });

      await handleRelayMessage(deps, {
        connectionId: "conn-1",
        envelope: authEnvelope(token),
      });

      expect(room.closed).toEqual(["conn-1"]);
      expect(room.sentToConnection).toHaveLength(0);
      expect(await room.isConnectionInRoom("conn-1", "some-other-family")).toBe(false);
    });

    it("closes the connection for a malformed auth payload", async () => {
      const room = new FakeRelayRoomPort();
      const deps = buildDeps(room);

      await handleRelayMessage(deps, {
        connectionId: "conn-1",
        envelope: { type: "auth", payload: "not json", timestamp: NOW.toISOString() },
      });

      expect(room.closed).toEqual(["conn-1"]);
    });
  });

  describe("other envelope types from an already-authed connection", () => {
    it("forwards the envelope verbatim to every other connection in the room", async () => {
      const room = new FakeRelayRoomPort();
      const deps = buildDeps(room);
      await room.joinRoom("conn-1", FAMILY_ID);
      const envelope: RelayEnvelope = {
        type: "publish",
        payload: '{"todoItems":[]}',
        timestamp: NOW.toISOString(),
      };

      await handleRelayMessage(deps, { connectionId: "conn-1", envelope });

      expect(room.broadcasts).toEqual([
        { familyId: FAMILY_ID, excludeConnectionId: "conn-1", envelope },
      ]);
      expect(room.closed).toHaveLength(0);
    });

    it("forwards full_state exactly like any other type, without inspecting payload", async () => {
      const room = new FakeRelayRoomPort();
      const deps = buildDeps(room);
      await room.joinRoom("conn-2", FAMILY_ID);
      const envelope: RelayEnvelope = {
        type: "full_state",
        payload: '{"todoItems":[],"recurringTemplates":[],"profiles":[]}',
        timestamp: NOW.toISOString(),
      };

      await handleRelayMessage(deps, { connectionId: "conn-2", envelope });

      expect(room.broadcasts).toEqual([
        { familyId: FAMILY_ID, excludeConnectionId: "conn-2", envelope },
      ]);
    });
  });

  describe("other envelope types from a connection that never authed", () => {
    it("closes the connection instead of forwarding", async () => {
      const room = new FakeRelayRoomPort();
      const deps = buildDeps(room);
      const envelope: RelayEnvelope = {
        type: "publish",
        payload: '{"todoItems":[]}',
        timestamp: NOW.toISOString(),
      };

      await handleRelayMessage(deps, { connectionId: "conn-3", envelope });

      expect(room.closed).toEqual(["conn-3"]);
      expect(room.broadcasts).toHaveLength(0);
    });
  });
});
