import * as authorization from "@pulumi/azure-native/authorization";
import {
  ALLOWLIST_SECRET_NAME,
  RELAY_TOKEN_SIGNING_KEY_SECRET_NAME,
  ResourceNamer,
  TEST_AUTH_SECRET_NAME,
} from "@family-sync/infra-shared";
import { createApiContainerApp } from "./api-container-app";
import { createManagedEnvironment } from "./container-apps-environment";
import { loadComputeSettings } from "./config";
import { grantSecretRead } from "./rbac";
import { createRelayContainerApp } from "./relay-container-app";
import {
  lookupKeyVault,
  lookupLogAnalyticsWorkspace,
  lookupResourceGroup,
} from "./storage-lookup";
import {
  createWebPubSubDiagnostics,
  createWebPubSubHub,
  createWebPubSubService,
} from "./web-pub-sub";

const settings = loadComputeSettings();
const computeNamer = new ResourceNamer(settings.stack, "compute");
const storageNamer = new ResourceNamer(settings.stack, "storage");
const subscriptionId = authorization
  .getClientConfigOutput()
  .apply((c) => c.subscriptionId);

const resourceGroup = lookupResourceGroup(storageNamer);
const keyVault = lookupKeyVault(storageNamer, resourceGroup.name);
const logAnalytics = lookupLogAnalyticsWorkspace(storageNamer, resourceGroup.name);

const webPubSub = createWebPubSubService(
  computeNamer,
  resourceGroup.name,
  resourceGroup.location,
  settings.familyId,
);
const environment = createManagedEnvironment(
  computeNamer,
  resourceGroup.name,
  resourceGroup.location,
  logAnalytics,
);

const containerAppContext = {
  namer: computeNamer,
  resourceGroupName: resourceGroup.name,
  location: resourceGroup.location,
  environment,
  settings,
  keyVault,
};
const relayApp = createRelayContainerApp({
  ...containerAppContext,
  webPubSubConnectionString: webPubSub.connectionString,
  familyId: settings.familyId,
});
const apiApp = createApiContainerApp(containerAppContext);

const relayWebhookUrl = relayApp.latestRevisionFqdn.apply(
  (fqdn) => `https://${fqdn}/webhooks/web-pubsub`,
);
createWebPubSubHub(
  webPubSub.service,
  resourceGroup.name,
  webPubSub.hubName,
  relayWebhookUrl,
);
createWebPubSubDiagnostics(webPubSub.service, logAnalytics.id);

const apiPrincipalId = apiApp.identity.apply((identity) => identity?.principalId ?? "");
const relayPrincipalId = relayApp.identity.apply(
  (identity) => identity?.principalId ?? "",
);

const rbacContext = { keyVaultId: keyVault.id, subscriptionId };
grantSecretRead({
  ...rbacContext,
  name: "api-reads-allowlist",
  principalId: apiPrincipalId,
  secretName: ALLOWLIST_SECRET_NAME,
});
grantSecretRead({
  ...rbacContext,
  name: "api-reads-relay-signing-key",
  principalId: apiPrincipalId,
  secretName: RELAY_TOKEN_SIGNING_KEY_SECRET_NAME,
});
grantSecretRead({
  ...rbacContext,
  name: "relay-reads-relay-signing-key",
  principalId: relayPrincipalId,
  secretName: RELAY_TOKEN_SIGNING_KEY_SECRET_NAME,
});
if (settings.allowTestAuthRequested && settings.stack === "dev") {
  grantSecretRead({
    ...rbacContext,
    name: "api-reads-test-auth-secret",
    principalId: apiPrincipalId,
    secretName: TEST_AUTH_SECRET_NAME,
  });
}

export const apiUrl = apiApp.latestRevisionFqdn.apply((fqdn) => `https://${fqdn}`);
export const relayWebhookUrlOutput = relayWebhookUrl;
export const webPubSubHostName = webPubSub.service.hostName;
