import {
  configureConsoleLogging,
  createConsoleLogger,
  createRelayDependencies,
} from "@family-sync/core";
import { loadAppSettings } from "./config";
import { Server } from "./server";

configureConsoleLogging();
const settings = loadAppSettings();
const deps = createRelayDependencies({
  familyId: settings.FAMILY_ID,
  relayTokenSigningKey: settings.RELAY_TOKEN_SIGNING_KEY,
  webPubSubConnectionString: settings.WEBPUBSUB_CONNECTION_STRING,
  webPubSubHubName: settings.WEBPUBSUB_HUB_NAME,
});
const server = new Server(deps, createConsoleLogger());
server.listen(settings.PORT);
