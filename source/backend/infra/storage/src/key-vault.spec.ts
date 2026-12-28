import { describe, expect, it } from "bun:test";
import { promiseOf } from "@family-sync/infra-shared/testing";
import { createKeyVault } from "./key-vault";
import { buildStorageFixture } from "./testing/fixtures";

describe("createKeyVault", () => {
  it("uses RBAC authorization, not the legacy access-policy list, on the standard SKU", async () => {
    const { recorded, namer, resourceGroup, location, tenantId } =
      await buildStorageFixture("dev");
    const { vault } = createKeyVault({
      namer,
      stack: "dev",
      resourceGroup,
      location,
      tenantId,
    });
    await promiseOf(vault.id);

    const kv = recorded.find((r) => r.type === "azure-native:keyvault:Vault");
    const properties = kv?.inputs.properties as {
      enableRbacAuthorization: boolean;
      sku: unknown;
    };
    expect(properties.enableRbacAuthorization).toBe(true);
    expect(properties.sku).toEqual({ family: "A", name: "standard" });
    expect(kv?.name).toBe("kv-familysync-dev");
  });

  it("only creates a test-auth secret on the dev stack", async () => {
    const dev = await buildStorageFixture("dev");
    const devResult = createKeyVault({ ...dev, stack: "dev" });
    expect(devResult.testAuthSecretName).toBe("test-auth-secret");

    const prod = await buildStorageFixture("prod");
    const prodResult = createKeyVault({ ...prod, stack: "prod" });
    expect(prodResult.testAuthSecretName).toBeUndefined();
  });
});
