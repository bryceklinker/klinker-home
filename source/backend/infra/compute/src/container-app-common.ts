import * as pulumi from "@pulumi/pulumi";
import type { app as appInputs } from "@pulumi/azure-native/types/input";
import type { ComputeSettings } from "./config";

export const CONTAINER_PORT = 3000;
export const GHCR_SERVER = "ghcr.io";
export const GHCR_PULL_TOKEN_SECRET = "ghcr-pull-token";

export function registryCredentials(
  settings: ComputeSettings,
): appInputs.RegistryCredentialsArgs {
  return {
    server: GHCR_SERVER,
    username: settings.ghcrPullUsername,
    passwordSecretRef: GHCR_PULL_TOKEN_SECRET,
  };
}

export function keyVaultSecretRef(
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
