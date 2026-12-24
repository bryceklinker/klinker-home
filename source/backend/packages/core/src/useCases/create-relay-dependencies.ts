import { StaticSigningKeyProvider } from "../adapters/staticSigningKeyProvider";
import { WebPubSubRoomAdapter } from "../adapters/web-pub-sub-room-adapter";
import type { RelayMessageDependencies } from "./handle-relay-message";

export type RelayConfig = {
  familyId: string;
  relayTokenSigningKey: string;
  webPubSubConnectionString: string;
  webPubSubHubName: string;
};

export function createRelayDependencies(config: RelayConfig): RelayMessageDependencies {
  return {
    room: new WebPubSubRoomAdapter(
      config.webPubSubConnectionString,
      config.webPubSubHubName,
    ),
    signingKeyProvider: new StaticSigningKeyProvider(config.relayTokenSigningKey),
    familyId: config.familyId,
  };
}
