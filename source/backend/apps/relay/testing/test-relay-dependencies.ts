import { SignJWT } from "jose";
import type {
  RelayEnvelope,
  RelayMessageDependencies,
  RelayRoomPort,
} from "@family-sync/core";

export const TEST_FAMILY_ID = "family-1";
export const TEST_SIGNING_KEY = new TextEncoder().encode("test-relay-signing-key");

export class InMemoryRelayRoomPort implements RelayRoomPort {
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

export type TestRelayDependenciesOverrides = {
  room?: RelayRoomPort;
};

export function createTestRelayDependencies(
  overrides: TestRelayDependenciesOverrides = {},
): RelayMessageDependencies {
  return {
    room: overrides.room ?? new InMemoryRelayRoomPort(),
    signingKeyProvider: { getSigningKey: async () => TEST_SIGNING_KEY },
    familyId: TEST_FAMILY_ID,
  };
}

export async function signValidRelayToken(
  overrides: Record<string, unknown> = {},
): Promise<string> {
  return new SignJWT({
    sub: "apple-sub-123",
    familyId: TEST_FAMILY_ID,
    exp: Math.floor(Date.now() / 1000) + 3600,
    ...overrides,
  })
    .setProtectedHeader({ alg: "HS256" })
    .sign(TEST_SIGNING_KEY);
}
