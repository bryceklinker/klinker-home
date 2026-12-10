import { describe, expect, it } from "bun:test";
import { createEnvSigningKeyProvider } from "../../src/adapters/envSigningKeyProvider";

describe("createEnvSigningKeyProvider", () => {
  it("returns the configured key material as bytes", async () => {
    const provider = createEnvSigningKeyProvider({
      RELAY_TOKEN_SIGNING_KEY: "super-secret-key-material",
    });

    const key = await provider.getSigningKey();

    expect(new TextDecoder().decode(key)).toBe("super-secret-key-material");
  });

  it("rejects when the env var is unset", async () => {
    const provider = createEnvSigningKeyProvider({});

    await expect(provider.getSigningKey()).rejects.toThrow();
  });
});
