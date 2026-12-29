import { describe, expect, it } from "bun:test";
import * as pulumi from "@pulumi/pulumi";
import { ALLOWLIST_SECRET_NAME } from "@family-sync/infra-shared";
import { promiseOf } from "@family-sync/infra-shared/testing";
import { createApiContainerApp } from "./api-container-app";
import { grantSecretRead } from "./rbac";
import { buildComputeFixture, buildTestSettings } from "./testing/fixtures";

const KEY_VAULT_SECRETS_USER_ROLE_ID = "4633458b-17de-408a-b874-0445c86b69e6";

describe("grantSecretRead", () => {
  it("targets the given principal, the Key Vault Secrets User role, and exactly one named secret", async () => {
    const { recorded, keyVault } = await buildComputeFixture("dev");
    const assignment = grantSecretRead({
      name: "test-assignment",
      keyVaultId: keyVault.id,
      principalId: pulumi.output("some-principal-id"),
      secretName: ALLOWLIST_SECRET_NAME,
      subscriptionId: pulumi.output("sub-id"),
    });
    await promiseOf(assignment.id);

    const roleAssignment = recorded.find(
      (r) => r.type === "azure-native:authorization:RoleAssignment",
    );
    expect(roleAssignment?.inputs.principalId).toBe("some-principal-id");
    expect(roleAssignment?.inputs.roleDefinitionId).toContain(
      KEY_VAULT_SECRETS_USER_ROLE_ID,
    );
    expect(roleAssignment?.inputs.condition).toContain(ALLOWLIST_SECRET_NAME);
  });

  it("resolves the Key Vault scope by name lookup, matching the storage stack's own deterministic name", async () => {
    const { keyVault } = await buildComputeFixture("dev");
    const resolvedVaultId = await promiseOf(keyVault.id);
    expect(resolvedVaultId).toContain("kv-familysync-dev");
  });

  it("wires a real Container App's own managed identity into the role assignment -- not a stand-in id", async () => {
    const { recorded, computeNamer, resourceGroup, keyVault, environment } =
      await buildComputeFixture("dev");
    const settings = buildTestSettings({ stack: "dev" });
    const apiApp = createApiContainerApp({
      namer: computeNamer,
      resourceGroupName: resourceGroup.name,
      location: resourceGroup.location,
      environment,
      settings,
      keyVault,
    });
    const apiPrincipalId = apiApp.identity.apply(
      (identity) => identity?.principalId ?? "",
    );

    const assignment = grantSecretRead({
      name: "api-reads-allowlist",
      keyVaultId: keyVault.id,
      principalId: apiPrincipalId,
      secretName: ALLOWLIST_SECRET_NAME,
      subscriptionId: pulumi.output("sub-id"),
    });
    await promiseOf(assignment.id);

    const resolvedPrincipalId = await promiseOf(apiPrincipalId);
    const roleAssignment = recorded.find(
      (r) => r.type === "azure-native:authorization:RoleAssignment",
    );
    expect(roleAssignment?.inputs.principalId).toBe(resolvedPrincipalId);
    expect(resolvedPrincipalId).toBe("ca-familysync-api-dev-principal-id");
  });
});
