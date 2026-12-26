import {
  configureConsoleLogging,
  createConsoleLogger,
  createSignInDependencies,
} from "@family-sync/core";
import { loadAppSettings } from "./config";
import { Server } from "./server";

configureConsoleLogging();
const settings = loadAppSettings();
const deps = createSignInDependencies({
  appleAudience: settings.APPLE_AUDIENCE,
  familyId: settings.FAMILY_ID,
  familyAllowedEmails: settings.FAMILY_ALLOWED_EMAILS,
  relayTokenSigningKey: settings.RELAY_TOKEN_SIGNING_KEY,
});
const server = new Server(deps, createConsoleLogger(), {
  isEnabled: settings.ALLOW_TEST_AUTH,
  secret: settings.TEST_AUTH_SECRET,
});
server.listen(settings.PORT, settings.HOST);
