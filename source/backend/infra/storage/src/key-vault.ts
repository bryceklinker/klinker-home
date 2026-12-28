import * as pulumi from "@pulumi/pulumi";
import * as keyvault from "@pulumi/azure-native/keyvault";
import * as resources from "@pulumi/azure-native/resources";
import * as random from "@pulumi/random";
import {
  RELAY_TOKEN_SIGNING_KEY_SECRET_NAME,
  ResourceNamer,
  TEST_AUTH_SECRET_NAME,
} from "@family-sync/infra-shared";

export interface KeyVaultResult {
  readonly vault: keyvault.Vault;
  readonly testAuthSecretName: string | undefined;
}

export interface CreateKeyVaultArgs {
  readonly namer: ResourceNamer;
  readonly stack: string;
  readonly resourceGroup: resources.ResourceGroup;
  readonly location: string;
  readonly tenantId: pulumi.Input<string>;
}

export function createKeyVault(args: CreateKeyVaultArgs): KeyVaultResult {
  const { namer, stack, resourceGroup, location, tenantId } = args;
  const vaultName = namer.name("key-vault");
  const vault = new keyvault.Vault(vaultName, {
    vaultName,
    resourceGroupName: resourceGroup.name,
    location,
    properties: {
      tenantId,
      sku: { family: "A", name: "standard" },
      enableRbacAuthorization: true,
      enableSoftDelete: true,
    },
  });

  createGeneratedSecret(RELAY_TOKEN_SIGNING_KEY_SECRET_NAME, 64, vault, resourceGroup);

  const testAuthSecretName = stack === "dev" ? TEST_AUTH_SECRET_NAME : undefined;
  if (testAuthSecretName) {
    createGeneratedSecret(testAuthSecretName, 48, vault, resourceGroup);
  }

  return { vault, testAuthSecretName };
}

function createGeneratedSecret(
  secretName: string,
  length: number,
  vault: keyvault.Vault,
  resourceGroup: resources.ResourceGroup,
): void {
  const password = new random.RandomPassword(secretName, { length, special: false });
  new keyvault.Secret(
    secretName,
    {
      vaultName: vault.name,
      resourceGroupName: resourceGroup.name,
      secretName,
      properties: { value: password.result },
    },
    { parent: vault },
  );
}
