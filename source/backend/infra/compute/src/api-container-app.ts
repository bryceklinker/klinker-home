import * as pulumi from "@pulumi/pulumi";
import * as app from "@pulumi/azure-native/app";
import type { app as appInputs } from "@pulumi/azure-native/types/input";
import {
  ALLOWLIST_SECRET_NAME,
  RELAY_TOKEN_SIGNING_KEY_SECRET_NAME,
  ResourceNamer,
  TEST_AUTH_SECRET_NAME,
} from "@family-sync/infra-shared";
import { resolveTestAuthEnv } from "./allow-test-auth-guard";
import {
  CONTAINER_PORT,
  GHCR_PULL_TOKEN_SECRET,
  GHCR_SERVER,
  keyVaultSecretRef,
  registryCredentials,
} from "./container-app-common";
import type { ComputeSettings } from "./config";
import type { KeyVaultLookup } from "./storage-lookup";

export interface ApiContainerAppArgs {
  readonly namer: ResourceNamer;
  readonly resourceGroupName: string;
  readonly location: pulumi.Input<string>;
  readonly environment: app.ManagedEnvironment;
  readonly settings: ComputeSettings;
  readonly keyVault: KeyVaultLookup;
}

function apiSecrets(args: ApiContainerAppArgs): appInputs.SecretArgs[] {
  const { settings, keyVault } = args;
  const secrets = [
    { name: GHCR_PULL_TOKEN_SECRET, value: settings.ghcrPullToken },
    keyVaultSecretRef(ALLOWLIST_SECRET_NAME, keyVault.vaultUri, ALLOWLIST_SECRET_NAME),
    keyVaultSecretRef(
      RELAY_TOKEN_SIGNING_KEY_SECRET_NAME,
      keyVault.vaultUri,
      RELAY_TOKEN_SIGNING_KEY_SECRET_NAME,
    ),
  ];

  const testAuthEnv = resolveTestAuthEnv(
    settings.stack,
    settings.allowTestAuthRequested,
    TEST_AUTH_SECRET_NAME,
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

function apiEnv(args: ApiContainerAppArgs): appInputs.EnvironmentVarArgs[] {
  const { settings } = args;
  const env = [
    { name: "APPLE_AUDIENCE", value: settings.appleAudience },
    { name: "FAMILY_ID", value: settings.familyId },
    { name: "FAMILY_ALLOWED_EMAILS", secretRef: ALLOWLIST_SECRET_NAME },
    { name: "RELAY_TOKEN_SIGNING_KEY", secretRef: RELAY_TOKEN_SIGNING_KEY_SECRET_NAME },
  ];

  const testAuthEnv = resolveTestAuthEnv(
    settings.stack,
    settings.allowTestAuthRequested,
    TEST_AUTH_SECRET_NAME,
  );
  if (testAuthEnv) {
    env.push({ name: "ALLOW_TEST_AUTH", value: testAuthEnv.ALLOW_TEST_AUTH });
    env.push({ name: "TEST_AUTH_SECRET", secretRef: testAuthEnv.TEST_AUTH_SECRET });
  }
  return env;
}

export function createApiContainerApp(args: ApiContainerAppArgs): app.ContainerApp {
  const { namer, resourceGroupName, location, environment, settings } = args;
  const name = namer.name("container-app-api");

  return new app.ContainerApp(
    name,
    {
      containerAppName: name,
      resourceGroupName,
      location,
      environmentId: environment.id,
      identity: { type: "SystemAssigned" },
      configuration: {
        activeRevisionsMode: "Single",
        ingress: { external: true, targetPort: CONTAINER_PORT },
        registries: [registryCredentials(settings)],
        secrets: apiSecrets(args),
      },
      template: {
        containers: [
          {
            name: "api",
            image: `${GHCR_SERVER}/${settings.imageRepository}/auth-api:${settings.apiImageTag}`,
            resources: { cpu: 0.25, memory: "0.5Gi" },
            env: apiEnv(args),
          },
        ],
        scale: { minReplicas: 0, maxReplicas: 1 },
      },
    },
    { dependsOn: [environment] },
  );
}
