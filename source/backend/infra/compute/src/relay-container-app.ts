import * as pulumi from "@pulumi/pulumi";
import * as app from "@pulumi/azure-native/app";
import type { app as appInputs } from "@pulumi/azure-native/types/input";
import {
  RELAY_TOKEN_SIGNING_KEY_SECRET_NAME,
  ResourceNamer,
} from "@family-sync/infra-shared";
import {
  CONTAINER_PORT,
  GHCR_PULL_TOKEN_SECRET,
  GHCR_SERVER,
  keyVaultSecretRef,
  registryCredentials,
} from "./container-app-common";
import type { ComputeSettings } from "./config";
import type { KeyVaultLookup } from "./storage-lookup";

const WEB_PUB_SUB_CONNECTION_STRING_SECRET = "webpubsub-connection-string";

export interface RelayContainerAppArgs {
  readonly namer: ResourceNamer;
  readonly resourceGroupName: string;
  readonly location: pulumi.Input<string>;
  readonly environment: app.ManagedEnvironment;
  readonly settings: ComputeSettings;
  readonly keyVault: KeyVaultLookup;
  readonly webPubSubConnectionString: pulumi.Output<string>;
  readonly familyId: string;
}

function relaySecrets(args: RelayContainerAppArgs): appInputs.SecretArgs[] {
  const { settings, keyVault, webPubSubConnectionString } = args;
  return [
    { name: GHCR_PULL_TOKEN_SECRET, value: settings.ghcrPullToken },
    { name: WEB_PUB_SUB_CONNECTION_STRING_SECRET, value: webPubSubConnectionString },
    keyVaultSecretRef(
      RELAY_TOKEN_SIGNING_KEY_SECRET_NAME,
      keyVault.vaultUri,
      RELAY_TOKEN_SIGNING_KEY_SECRET_NAME,
    ),
  ];
}

function relayEnv(args: RelayContainerAppArgs): appInputs.EnvironmentVarArgs[] {
  const { familyId } = args;
  return [
    { name: "FAMILY_ID", value: familyId },
    { name: "RELAY_TOKEN_SIGNING_KEY", secretRef: RELAY_TOKEN_SIGNING_KEY_SECRET_NAME },
    {
      name: "WEBPUBSUB_CONNECTION_STRING",
      secretRef: WEB_PUB_SUB_CONNECTION_STRING_SECRET,
    },
    { name: "WEBPUBSUB_HUB_NAME", value: familyId },
  ];
}

export function createRelayContainerApp(args: RelayContainerAppArgs): app.ContainerApp {
  const { namer, resourceGroupName, location, environment, settings } = args;
  const name = namer.name("container-app-relay");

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
        secrets: relaySecrets(args),
      },
      template: {
        containers: [
          {
            name: "relay",
            image: `${GHCR_SERVER}/${settings.imageRepository}/relay:${settings.relayImageTag}`,
            resources: { cpu: 0.25, memory: "0.5Gi" },
            env: relayEnv(args),
          },
        ],
        scale: { minReplicas: 0, maxReplicas: 1 },
      },
    },
    { dependsOn: [environment] },
  );
}
