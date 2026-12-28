import * as pulumi from "@pulumi/pulumi";
import * as authorization from "@pulumi/azure-native/authorization";
import * as keyvault from "@pulumi/azure-native/keyvault";
import * as resources from "@pulumi/azure-native/resources";
import * as random from "@pulumi/random";

// Built-in "Key Vault Secrets User" role: data-plane read (get/list) on
// secrets, nothing else -- the least privilege a Container App's identity
// needs to read a secret value.
const KEY_VAULT_SECRETS_USER_ROLE_ID = "4633458b-17de-408a-b874-0445c86b69e6";

// The allowlist's value is never written by Pulumi -- the separate
// allowlist-publish workflow (auth-design.md) owns it via
// `az keyvault secret set`, so membership changes never need a redeploy.
// Only the secret *name* (for wiring a Container App's keyVaultUrl
// reference) and the vault itself are this program's concern.
export const ALLOWLIST_SECRET_NAME = "allowed-emails";
const RELAY_TOKEN_SIGNING_KEY_SECRET_NAME = "relay-token-signing-key";
const TEST_AUTH_SECRET_NAME = "test-auth-secret";

export interface KeyVaultResult {
  readonly vault: keyvault.Vault;
  readonly vaultUri: pulumi.Output<string>;
  readonly relayTokenSigningKeySecretName: string;
  readonly testAuthSecretName: string | undefined;
}

export function createKeyVault(
  stack: string,
  resourceGroup: resources.ResourceGroup,
  location: string,
  tenantId: pulumi.Input<string>,
): KeyVaultResult {
  const vaultName = `kv-familysync-${stack}`;
  const vault = new keyvault.Vault(vaultName, {
    vaultName,
    resourceGroupName: resourceGroup.name,
    location,
    properties: {
      tenantId,
      sku: { family: "A", name: "standard" },
      // RBAC authorization, not the legacy access-policy list -- the
      // Container Apps' managed identities get access via
      // grantSecretRead's role assignments below, scoped per secret.
      enableRbacAuthorization: true,
      enableSoftDelete: true,
    },
  });

  // RELAY_TOKEN_SIGNING_KEY: both apps/api and apps/relay need the exact
  // same value (backend-relay-design.md's "Relay token signing-key
  // sourcing") -- generated once here and handed to both via a Key Vault
  // reference rather than duplicated as two separate Pulumi config
  // secrets.
  const relayTokenSigningKeyPassword = new random.RandomPassword(
    RELAY_TOKEN_SIGNING_KEY_SECRET_NAME,
    { length: 64, special: false },
  );
  new keyvault.Secret(
    RELAY_TOKEN_SIGNING_KEY_SECRET_NAME,
    {
      vaultName: vault.name,
      resourceGroupName: resourceGroup.name,
      secretName: RELAY_TOKEN_SIGNING_KEY_SECRET_NAME,
      properties: { value: relayTokenSigningKeyPassword.result },
    },
    { parent: vault },
  );

  const testAuthSecretName = stack === "dev" ? TEST_AUTH_SECRET_NAME : undefined;
  if (testAuthSecretName) {
    const testAuthSecretPassword = new random.RandomPassword(testAuthSecretName, {
      length: 48,
      special: false,
    });
    new keyvault.Secret(
      testAuthSecretName,
      {
        vaultName: vault.name,
        resourceGroupName: resourceGroup.name,
        secretName: testAuthSecretName,
        properties: { value: testAuthSecretPassword.result },
      },
      { parent: vault },
    );
  }

  return {
    vault,
    vaultUri: vault.properties.apply((properties) => properties.vaultUri),
    relayTokenSigningKeySecretName: RELAY_TOKEN_SIGNING_KEY_SECRET_NAME,
    testAuthSecretName,
  };
}

/**
 * Grants `principalId` read access to exactly one named secret in `vault`
 * -- never the whole vault -- via an Azure ABAC role-assignment condition.
 * The allowlist secret is the literal case this scoping exists for: an
 * identity that only needs the allowlist should not incidentally be able
 * to read the relay signing key or the dev-only test-auth secret sitting
 * in the same vault.
 */
export interface GrantSecretReadArgs {
  readonly name: string;
  readonly vault: keyvault.Vault;
  readonly principalId: pulumi.Input<string>;
  readonly secretName: string;
  readonly subscriptionId: pulumi.Input<string>;
}

export function grantSecretRead(args: GrantSecretReadArgs): authorization.RoleAssignment {
  const { name, vault, principalId, secretName, subscriptionId } = args;
  const roleAssignmentId = new random.RandomUuid(name);
  const roleDefinitionId = pulumi.interpolate`/subscriptions/${subscriptionId}/providers/Microsoft.Authorization/roleDefinitions/${KEY_VAULT_SECRETS_USER_ROLE_ID}`;

  return new authorization.RoleAssignment(
    name,
    {
      roleAssignmentName: roleAssignmentId.result,
      principalId,
      principalType: "ServicePrincipal",
      roleDefinitionId,
      scope: vault.id,
      condition: secretReadCondition(secretName),
      conditionVersion: "2.0",
    },
    { parent: vault },
  );
}

function secretReadCondition(secretName: string): string {
  return (
    `((!(ActionMatches{'Microsoft.KeyVault/vaults/secrets/readMetadata/action'} OR ` +
    `ActionMatches{'Microsoft.KeyVault/vaults/secrets/getSecret/action'}))` +
    ` OR (@Resource[Microsoft.KeyVault/vaults/secrets:name<$key_case_insensitive$>] ` +
    `StringEqualsIgnoreCase '${secretName}'))`
  );
}
