import * as pulumi from "@pulumi/pulumi";
import * as authorization from "@pulumi/azure-native/authorization";
import * as random from "@pulumi/random";

const KEY_VAULT_SECRETS_USER_ROLE_ID = "4633458b-17de-408a-b874-0445c86b69e6";

export interface GrantSecretReadArgs {
  readonly name: string;
  readonly keyVaultId: pulumi.Input<string>;
  readonly principalId: pulumi.Input<string>;
  readonly secretName: string;
  readonly subscriptionId: pulumi.Input<string>;
}

// Scoped to exactly one named secret via an Azure ABAC condition, never
// the whole vault, so a principal granted read on one secret can't
// incidentally read another sitting in the same vault.
export function grantSecretRead(args: GrantSecretReadArgs): authorization.RoleAssignment {
  const { name, keyVaultId, principalId, secretName, subscriptionId } = args;
  const roleAssignmentId = new random.RandomUuid(name);
  const roleDefinitionId = pulumi.interpolate`/subscriptions/${subscriptionId}/providers/Microsoft.Authorization/roleDefinitions/${KEY_VAULT_SECRETS_USER_ROLE_ID}`;

  return new authorization.RoleAssignment(name, {
    roleAssignmentName: roleAssignmentId.result,
    principalId,
    principalType: "ServicePrincipal",
    roleDefinitionId,
    scope: keyVaultId,
    condition: secretReadCondition(secretName),
    conditionVersion: "2.0",
  });
}

function secretReadCondition(secretName: string): string {
  return (
    `((!(ActionMatches{'Microsoft.KeyVault/vaults/secrets/readMetadata/action'} OR ` +
    `ActionMatches{'Microsoft.KeyVault/vaults/secrets/getSecret/action'}))` +
    ` OR (@Resource[Microsoft.KeyVault/vaults/secrets:name<$key_case_insensitive$>] ` +
    `StringEqualsIgnoreCase '${secretName}'))`
  );
}
