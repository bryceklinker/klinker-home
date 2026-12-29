import * as authorization from "@pulumi/azure-native/authorization";
import { ResourceNamer } from "@family-sync/infra-shared";
import { createBudgetAlert } from "./budget";
import { loadStorageSettings } from "./config";
import { createKeyVault } from "./key-vault";
import { createLogAnalytics } from "./log-analytics";
import { createResourceGroup } from "./resource-group";

const settings = loadStorageSettings();
const namer = new ResourceNamer(settings.stack, "storage");
const tenantId = authorization.getClientConfigOutput().apply((c) => c.tenantId);
const subscriptionId = authorization
  .getClientConfigOutput()
  .apply((c) => c.subscriptionId);

const resourceGroup = createResourceGroup(namer, settings.location);
const logAnalytics = createLogAnalytics(namer, resourceGroup, settings.location);
const keyVault = createKeyVault({
  namer,
  stack: settings.stack,
  resourceGroup,
  location: settings.location,
  tenantId,
  allowedEmails: settings.allowedEmails,
});
createBudgetAlert({
  namer,
  resourceGroup,
  subscriptionId,
  amountUsd: settings.budgetAmountUsd,
  alertEmails: settings.budgetAlertEmails,
});

export const resourceGroupName = resourceGroup.name;
export const keyVaultName = keyVault.vault.name;
export const logAnalyticsWorkspaceName = logAnalytics.workspace.name;
