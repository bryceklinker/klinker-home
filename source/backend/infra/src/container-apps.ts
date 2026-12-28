import * as pulumi from "@pulumi/pulumi";
import * as app from "@pulumi/azure-native/app";
import * as resources from "@pulumi/azure-native/resources";
import type { app as appInputs } from "@pulumi/azure-native/types/input";
import { resolveTestAuthEnv } from "./allow-test-auth-guard";
import type { InfraSettings } from "./config";
import { ALLOWLIST_SECRET_NAME, type KeyVaultResult } from "./key-vault";
import type { LogAnalyticsResult } from "./log-analytics";

const CONTAINER_PORT = 3000;
const GHCR_SERVER = "ghcr.io";
const GHCR_PULL_TOKEN_SECRET = "ghcr-pull-token";

export interface ContainerAppContext {
  readonly stack: string;
  readonly resourceGroup: resources.ResourceGroup;
  readonly location: string;
  readonly environment: app.ManagedEnvironment;
  readonly settings: InfraSettings;
  readonly keyVault: KeyVaultResult;
}

export function createManagedEnvironment(
  stack: string,
  resourceGroup: resources.ResourceGroup,
  location: string,
  logAnalytics: LogAnalyticsResult,
): app.ManagedEnvironment {
  const name = `cae-familysync-${stack}`;
  return new app.ManagedEnvironment(name, {
    environmentName: name,
    resourceGroupName: resourceGroup.name,
    location,
    appLogsConfiguration: {
      destination: "log-analytics",
      logAnalyticsConfiguration: {
        customerId: logAnalytics.customerId,
        sharedKey: logAnalytics.sharedKey,
      },
    },
  });
}

function registryCredentials(settings: InfraSettings): appInputs.RegistryCredentialsArgs {
  return {
    server: GHCR_SERVER,
    username: settings.ghcrPullUsername,
    passwordSecretRef: GHCR_PULL_TOKEN_SECRET,
  };
}

function keyVaultSecretRef(
  name: string,
  vaultUri: pulumi.Input<string>,
  secretName: string,
): appInputs.SecretArgs {
  return {
    name,
    keyVaultUrl: pulumi.interpolate`${vaultUri}secrets/${secretName}`,
    identity: "System",
  };
}

function containerAppArgs(
  context: ContainerAppContext,
  name: string,
  configuration: appInputs.ConfigurationArgs,
  template: appInputs.TemplateArgs,
): app.ContainerAppArgs {
  return {
    containerAppName: name,
    resourceGroupName: context.resourceGroup.name,
    location: context.location,
    environmentId: context.environment.id,
    identity: { type: "SystemAssigned" },
    configuration,
    template,
  };
}

function apiSecrets(context: ContainerAppContext): appInputs.SecretArgs[] {
  const { settings, keyVault } = context;
  const secrets = [
    { name: GHCR_PULL_TOKEN_SECRET, value: settings.ghcrPullToken },
    keyVaultSecretRef(ALLOWLIST_SECRET_NAME, keyVault.vaultUri, ALLOWLIST_SECRET_NAME),
    keyVaultSecretRef(
      keyVault.relayTokenSigningKeySecretName,
      keyVault.vaultUri,
      keyVault.relayTokenSigningKeySecretName,
    ),
  ];

  // The one call site that may ever turn ALLOW_TEST_AUTH on: a `null`
  // here means the env vars are simply omitted, never set to a
  // "false"-ish value, so there is nothing for app code to misread.
  const testAuthEnv = resolveTestAuthEnv(
    context.stack,
    settings.allowTestAuthRequested,
    keyVault.testAuthSecretName,
  );
  if (testAuthEnv) {
    secrets.push(
      keyVaultSecretRef(
        testAuthEnv.TEST_AUTH_SECRET,
        keyVault.vaultUri,
        testAuthEnv.TEST_AUTH_SECRET,
      ),
    );
  }
  return secrets;
}

function apiEnv(context: ContainerAppContext): appInputs.EnvironmentVarArgs[] {
  const { settings, keyVault } = context;
  const env = [
    { name: "APPLE_AUDIENCE", value: settings.appleAudience },
    { name: "FAMILY_ID", value: settings.familyId },
    { name: "FAMILY_ALLOWED_EMAILS", secretRef: ALLOWLIST_SECRET_NAME },
    {
      name: "RELAY_TOKEN_SIGNING_KEY",
      secretRef: keyVault.relayTokenSigningKeySecretName,
    },
  ];

  const testAuthEnv = resolveTestAuthEnv(
    context.stack,
    settings.allowTestAuthRequested,
    keyVault.testAuthSecretName,
  );
  if (testAuthEnv) {
    env.push({ name: "ALLOW_TEST_AUTH", value: testAuthEnv.ALLOW_TEST_AUTH });
    env.push({ name: "TEST_AUTH_SECRET", secretRef: testAuthEnv.TEST_AUTH_SECRET });
  }
  return env;
}

export function createApiContainerApp(context: ContainerAppContext): app.ContainerApp {
  const { stack, settings, environment } = context;
  const name = `ca-familysync-api-${stack}`;

  return new app.ContainerApp(
    name,
    containerAppArgs(
      context,
      name,
      {
        activeRevisionsMode: "Single",
        ingress: { external: true, targetPort: CONTAINER_PORT },
        registries: [registryCredentials(settings)],
        secrets: apiSecrets(context),
      },
      {
        containers: [
          {
            name: "api",
            image: `${GHCR_SERVER}/${settings.imageRepository}/auth-api:${settings.apiImageTag}`,
            resources: { cpu: 0.25, memory: "0.5Gi" },
            env: apiEnv(context),
          },
        ],
        // Scales to zero when idle -- the Always Free Container Apps
        // grant this is sized against (infrastructure-design.md's
        // always-free-tier table).
        scale: { minReplicas: 0, maxReplicas: 1 },
      },
    ),
    { dependsOn: [environment] },
  );
}

export interface RelayContext extends ContainerAppContext {
  readonly webPubSubConnectionString: pulumi.Output<string>;
  readonly familyId: string;
}

const WEB_PUB_SUB_CONNECTION_STRING_SECRET = "webpubsub-connection-string";

function relaySecrets(context: RelayContext): appInputs.SecretArgs[] {
  const { settings, keyVault, webPubSubConnectionString } = context;
  return [
    { name: GHCR_PULL_TOKEN_SECRET, value: settings.ghcrPullToken },
    { name: WEB_PUB_SUB_CONNECTION_STRING_SECRET, value: webPubSubConnectionString },
    keyVaultSecretRef(
      keyVault.relayTokenSigningKeySecretName,
      keyVault.vaultUri,
      keyVault.relayTokenSigningKeySecretName,
    ),
  ];
}

function relayEnv(context: RelayContext): appInputs.EnvironmentVarArgs[] {
  const { keyVault, familyId } = context;
  return [
    { name: "FAMILY_ID", value: familyId },
    {
      name: "RELAY_TOKEN_SIGNING_KEY",
      secretRef: keyVault.relayTokenSigningKeySecretName,
    },
    {
      name: "WEBPUBSUB_CONNECTION_STRING",
      secretRef: WEB_PUB_SUB_CONNECTION_STRING_SECRET,
    },
    { name: "WEBPUBSUB_HUB_NAME", value: familyId },
  ];
}

export function createRelayContainerApp(context: RelayContext): app.ContainerApp {
  const { stack, settings, environment } = context;
  const name = `ca-familysync-relay-${stack}`;

  return new app.ContainerApp(
    name,
    containerAppArgs(
      context,
      name,
      {
        activeRevisionsMode: "Single",
        ingress: { external: true, targetPort: CONTAINER_PORT },
        registries: [registryCredentials(settings)],
        secrets: relaySecrets(context),
      },
      {
        containers: [
          {
            name: "relay",
            image: `${GHCR_SERVER}/${settings.imageRepository}/relay:${settings.relayImageTag}`,
            resources: { cpu: 0.25, memory: "0.5Gi" },
            env: relayEnv(context),
          },
        ],
        scale: { minReplicas: 0, maxReplicas: 1 },
      },
    ),
    { dependsOn: [environment] },
  );
}
