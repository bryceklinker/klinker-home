import { verifyRelayToken } from "../domain/relay-token";
import type { RelayEnvelope, RelayRoomPort } from "../ports/relay-room-port";
import type { SigningKeyProvider } from "../ports/signing-key-provider";

export type RelayMessageDependencies = {
  room: RelayRoomPort;
  signingKeyProvider: SigningKeyProvider;
  familyId: string;
  clock?: () => Date;
};

export type RelayMessageInput = {
  connectionId: string;
  envelope: RelayEnvelope;
};

export async function handleRelayMessage(
  deps: RelayMessageDependencies,
  input: RelayMessageInput,
): Promise<void> {
  if (input.envelope.type === "auth") return handleAuth(deps, input);
  return handleForward(deps, input);
}

async function handleAuth(
  deps: RelayMessageDependencies,
  input: RelayMessageInput,
): Promise<void> {
  const token = parseAuthToken(input.envelope.payload);
  const claims = token ? await verifyToken(deps, token) : null;
  if (!claims || claims.familyId !== deps.familyId) {
    return deps.room.closeConnection(input.connectionId);
  }

  await deps.room.joinRoom(input.connectionId, claims.familyId);
  await deps.room.sendToConnection(input.connectionId, buildAuthOkEnvelope(deps, input));
}

async function verifyToken(deps: RelayMessageDependencies, token: string) {
  const signingKey = await deps.signingKeyProvider.getSigningKey();
  const now = deps.clock?.() ?? new Date();
  return verifyRelayToken(token, signingKey, now);
}

function parseAuthToken(payload: string): string | null {
  try {
    const parsed: unknown = JSON.parse(payload);
    const token = (parsed as { token?: unknown })?.token;
    return typeof token === "string" ? token : null;
  } catch {
    return null;
  }
}

function buildAuthOkEnvelope(
  deps: RelayMessageDependencies,
  input: RelayMessageInput,
): RelayEnvelope {
  const now = deps.clock?.() ?? new Date();
  return {
    type: "auth_ok",
    payload: JSON.stringify({ peerId: input.connectionId, connectedPeers: [] }),
    timestamp: now.toISOString(),
  };
}

async function handleForward(
  deps: RelayMessageDependencies,
  input: RelayMessageInput,
): Promise<void> {
  const inRoom = await deps.room.isConnectionInRoom(input.connectionId, deps.familyId);
  if (!inRoom) return deps.room.closeConnection(input.connectionId);

  return deps.room.broadcastToRoom(deps.familyId, input.connectionId, input.envelope);
}
