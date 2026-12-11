import { describe, expect, it } from "bun:test";
import { createAppContextFromEnv } from "./context";
import { AppleJwksHttpClient } from "./adapters/appleJwksHttpClient";
import { EnvAllowlistSource } from "./adapters/envAllowlistSource";
import { EnvSigningKeyProvider } from "./adapters/envSigningKeyProvider";

const VALID_ENV = {
  APPLE_AUDIENCE: "com.example.family-sync",
  FAMILY_ID: "family-1",
};

describe("createAppContextFromEnv", () => {
  it("builds a context wiring the real env-backed adapters and config", () => {
    const context = createAppContextFromEnv(VALID_ENV);

    expect(context.jwksClient).toBeInstanceOf(AppleJwksHttpClient);
    expect(context.allowlistSource).toBeInstanceOf(EnvAllowlistSource);
    expect(context.signingKeyProvider).toBeInstanceOf(EnvSigningKeyProvider);
    expect(context.issuer).toBe("https://appleid.apple.com");
    expect(context.audience).toBe("com.example.family-sync");
    expect(context.familyId).toBe("family-1");
    expect(context.tokenTtlSeconds).toBe(3600);
  });

  it("throws when APPLE_AUDIENCE is not configured", () => {
    expect(() => createAppContextFromEnv({ FAMILY_ID: "family-1" })).toThrow(
      "APPLE_AUDIENCE is not configured",
    );
  });

  it("throws when FAMILY_ID is not configured", () => {
    expect(() =>
      createAppContextFromEnv({ APPLE_AUDIENCE: "com.example.family-sync" }),
    ).toThrow("FAMILY_ID is not configured");
  });
});
