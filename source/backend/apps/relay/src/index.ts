import { createRelayDependencies } from "@family-sync/core";
import { loadAppSettings } from "./config";
import { Server } from "./server";

const settings = loadAppSettings();
const deps = createRelayDependencies({
  familyId: settings.FAMILY_ID,
  relayTokenSigningKey: settings.RELAY_TOKEN_SIGNING_KEY,
  webPubSubConnectionString: settings.WEBPUBSUB_CONNECTION_STRING,
  webPubSubHubName: settings.WEBPUBSUB_HUB_NAME,
});
const server = new Server(deps);
server.listen(settings.PORT);
