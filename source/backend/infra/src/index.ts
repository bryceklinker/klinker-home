// Deliberately not managed here: the Pulumi self-managed state backend
// (resource group + storage account + blob container this very program
// logs in via, scripts/bootstrap-pulumi-state.sh, issue #11) and any
// custom VNet. The state backend stays unmanaged/unimported by this
// stack on purpose -- importing it here would make the program that
// depends on the state backend also own the state backend's own storage,
// risking a delete-and-recreate of the thing it's reading state from.
// No custom VNet: Container Apps' own managed network is enough at
// family scale, so there's no network segment to stand up first.
import * as authorization from "@pulumi/azure-native/authorization";
import { createBudgetAlert } from "./budget";
import { loadInfraSettings } from "./config";
import {
  createApiContainerApp,
  createManagedEnvironment,
  createRelayContainerApp,
} from "./container-apps";
import { ALLOWLIST_SECRET_NAME, createKeyVault, grantSecretRead } from "./key-vault";
import { createLogAnalytics } from "./log-analytics";
import { createResourceGroup } from "./resource-group";
import {
  createWebPubSubDiagnostics,
  createWebPubSubHub,
  createWebPubSubService,
} from "./web-pubsub";

const settings = loadInfraSettings();
const clientConfig = authorization.getClientConfigOutput();
const subscriptionId = clientConfig.apply((c) => c.subscriptionId);
const tenantId = clientConfig.apply((c) => c.tenantId);

const resourceGroup = createResourceGroup(settings.stack, settings.location);
const logAnalytics = createLogAnalytics(settings.stack, resourceGroup, settings.location);
const keyVault = createKeyVault(
  settings.stack,
  resourceGroup,
  settings.location,
  tenantId,
);
const webPubSub = createWebPubSubService(
  settings.stack,
  resourceGroup,
  settings.location,
  settings.familyId,
);
const environment = createManagedEnvironment(
  settings.stack,
  resourceGroup,
  settings.location,
  logAnalytics,
);

const containerAppContext = {
  stack: settings.stack,
  resourceGroup,
  location: settings.location,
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
createWebPubSubHub(webPubSub.service, resourceGroup, webPubSub.hubName, relayWebhookUrl);
createWebPubSubDiagnostics(webPubSub.service, logAnalytics.workspace.id);

const apiPrincipalId = apiApp.identity.apply((identity) => identity?.principalId ?? "");
const relayPrincipalId = relayApp.identity.apply(
  (identity) => identity?.principalId ?? "",
);

const rbacContext = { vault: keyVault.vault, subscriptionId };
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
  secretName: keyVault.relayTokenSigningKeySecretName,
});
grantSecretRead({
  ...rbacContext,
  name: "relay-reads-relay-signing-key",
  principalId: relayPrincipalId,
  secretName: keyVault.relayTokenSigningKeySecretName,
});
if (keyVault.testAuthSecretName) {
  grantSecretRead({
    ...rbacContext,
    name: "api-reads-test-auth-secret",
    principalId: apiPrincipalId,
    secretName: keyVault.testAuthSecretName,
  });
}

createBudgetAlert({
  stack: settings.stack,
  resourceGroup,
  subscriptionId,
  amountUsd: settings.budgetAmountUsd,
  alertEmails: settings.budgetAlertEmails,
});

export const resourceGroupName = resourceGroup.name;
export const keyVaultUri = keyVault.vaultUri;
export const apiUrl = apiApp.latestRevisionFqdn.apply((fqdn) => `https://${fqdn}`);
export const relayWebhookUrlOutput = relayWebhookUrl;
export const webPubSubHostName = webPubSub.service.hostName;
export const logAnalyticsWorkspaceId = logAnalytics.workspace.id;
