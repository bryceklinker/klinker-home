export type RelayEnvelope = {
  type: string;
  payload: string;
  timestamp: string;
};

export interface RelayRoomPort {
  isConnectionInRoom(connectionId: string, familyId: string): Promise<boolean>;
  joinRoom(connectionId: string, familyId: string): Promise<void>;
  sendToConnection(connectionId: string, envelope: RelayEnvelope): Promise<void>;
  broadcastToRoom(
    familyId: string,
    excludeConnectionId: string,
    envelope: RelayEnvelope,
  ): Promise<void>;
  closeConnection(connectionId: string): Promise<void>;
}
