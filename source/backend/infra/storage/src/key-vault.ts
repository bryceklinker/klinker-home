import * as pulumi from "@pulumi/pulumi";
import * as keyvault from "@pulumi/azure-native/keyvault";
import * as resources from "@pulumi/azure-native/resources";
import * as random from "@pulumi/random";
import {
  ALLOWLIST_SECRET_NAME,
  RELAY_TOKEN_SIGNING_KEY_SECRET_NAME,
  ResourceNamer,
  TEST_AUTH_SECRET_NAME,
} from "@family-sync/infra-shared";

export interface KeyVaultResult {
  readonly vault: keyvault.Vault;
  readonly allowlistSecret: keyvault.Secret;
  readonly testAuthSecretName: string | undefined;
}

export interface CreateKeyVaultArgs {
  readonly namer: ResourceNamer;
  readonly stack: string;
  readonly resourceGroup: resources.ResourceGroup;
  readonly location: string;
  readonly tenantId: pulumi.Input<string>;
  readonly allowedEmails: pulumi.Input<string>;
}

export function createKeyVault(args: CreateKeyVaultArgs): KeyVaultResult {
  const { namer, stack, resourceGroup, location, tenantId, allowedEmails } = args;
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
  const allowlistSecret = createSecret(
    ALLOWLIST_SECRET_NAME,
    allowedEmails,
    vault,
    resourceGroup,
  );

  const testAuthSecretName = stack === "dev" ? TEST_AUTH_SECRET_NAME : undefined;
  if (testAuthSecretName) {
    createGeneratedSecret(testAuthSecretName, 48, vault, resourceGroup);
  }

  return { vault, allowlistSecret, testAuthSecretName };
}

function createGeneratedSecret(
  secretName: string,
  length: number,
  vault: keyvault.Vault,
  resourceGroup: resources.ResourceGroup,
): keyvault.Secret {
  const password = new random.RandomPassword(secretName, { length, special: false });
  return createSecret(secretName, password.result, vault, resourceGroup);
}

// The ARM/management-plane keyvault.Secret resource, not the az CLI's
// data-plane `az keyvault secret set` -- the OIDC principal's Contributor
// role (sufficient for the rest of this stack's `pulumi up`) already
// covers this, so writing the allowlist needs no extra Key Vault RBAC
// grant.
function createSecret(
  secretName: string,
  value: pulumi.Input<string>,
  vault: keyvault.Vault,
  resourceGroup: resources.ResourceGroup,
): keyvault.Secret {
  return new keyvault.Secret(
    secretName,
    {
      vaultName: vault.name,
      resourceGroupName: resourceGroup.name,
      secretName,
      properties: { value },
    },
    { parent: vault },
  );
}
