import { describe, expect, it } from "bun:test";
import * as pulumi from "@pulumi/pulumi";
import { createApiContainerApp } from "./container-apps";
import { ALLOWLIST_SECRET_NAME, createKeyVault, grantSecretRead } from "./key-vault";
import { buildBaseFixture, buildTestSettings } from "./testing/fixtures";
import { promiseOf } from "./testing/pulumi-mocks";

const KEY_VAULT_SECRETS_USER_ROLE_ID = "4633458b-17de-408a-b874-0445c86b69e6";

describe("createKeyVault", () => {
  it("uses RBAC authorization, not the legacy access-policy list", async () => {
    const { recorded, resourceGroup } = await buildBaseFixture("dev");
    const { vault } = createKeyVault(
      "dev",
      resourceGroup,
      "eastus2",
      pulumi.output("tenant-id"),
    );
    await promiseOf(vault.id);

    const kv = recorded.find((r) => r.type === "azure-native:keyvault:Vault");
    const properties = kv?.inputs.properties as {
      enableRbacAuthorization: boolean;
      sku: unknown;
    };
    expect(properties.enableRbacAuthorization).toBe(true);
    expect(properties.sku).toEqual({ family: "A", name: "standard" });
  });

  it("only creates a test-auth secret on the dev stack", async () => {
    const devFixture = await buildBaseFixture("dev");
    expect(devFixture.keyVault.testAuthSecretName).toBe("test-auth-secret");

    const prodFixture = await buildBaseFixture("prod");
    expect(prodFixture.keyVault.testAuthSecretName).toBeUndefined();
  });
});

describe("grantSecretRead", () => {
  it("targets the given principal, the Key Vault Secrets User role, and exactly one named secret", async () => {
    const { recorded, keyVault } = await buildBaseFixture("dev");
    const assignment = grantSecretRead({
      name: "test-assignment",
      vault: keyVault.vault,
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

  it("wires a real Container App's own managed identity into the role assignment -- not a stand-in id", async () => {
    const { recorded, environment, keyVault, resourceGroup } =
      await buildBaseFixture("dev");
    const settings = buildTestSettings({ stack: "dev" });
    const apiApp = createApiContainerApp({
      stack: "dev",
      resourceGroup,
      location: "eastus2",
      environment,
      settings,
      keyVault,
    });
    const apiPrincipalId = apiApp.identity.apply(
      (identity) => identity?.principalId ?? "",
    );

    const assignment = grantSecretRead({
      name: "api-reads-allowlist",
      vault: keyVault.vault,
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
