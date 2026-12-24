import { WebPubSubServiceClient } from "@azure/web-pubsub";
import type { RelayEnvelope, RelayRoomPort } from "../ports/relay-room-port";

export class WebPubSubRoomAdapter implements RelayRoomPort {
  private readonly client: WebPubSubServiceClient;

  constructor(connectionString: string, hubName: string) {
    this.client = new WebPubSubServiceClient(connectionString, hubName);
  }

  async isConnectionInRoom(connectionId: string, familyId: string): Promise<boolean> {
    const connections = await this.client.group(familyId).listConnections();
    for await (const member of connections) {
      if (member.connectionId === connectionId) return true;
    }
    return false;
  }

  async joinRoom(connectionId: string, familyId: string): Promise<void> {
    await this.client.group(familyId).addConnection(connectionId);
  }

  async sendToConnection(connectionId: string, envelope: RelayEnvelope): Promise<void> {
    await this.client.sendToConnection(connectionId, envelope);
  }

  async broadcastToRoom(
    familyId: string,
    excludeConnectionId: string,
    envelope: RelayEnvelope,
  ): Promise<void> {
    await this.client
      .group(familyId)
      .sendToAll(envelope, { excludedConnections: [excludeConnectionId] });
  }

  async closeConnection(connectionId: string): Promise<void> {
    await this.client.closeConnection(connectionId);
  }
}
