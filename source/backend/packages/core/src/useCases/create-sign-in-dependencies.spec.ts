import { describe, expect, it } from "bun:test";
import { createSignInDependencies } from "./create-sign-in-dependencies";
import { AppleJwksHttpClient } from "../adapters/apple-jwks-http-client";
import { StaticAllowlistSource } from "../adapters/static-allowlist-source";
import { StaticSigningKeyProvider } from "../adapters/static-signing-key-provider";

describe("createSignInDependencies", () => {
  it("wires the real adapters and config from already-validated settings", () => {
    const deps = createSignInDependencies({
      appleAudience: "com.example.family-sync",
      familyId: "family-1",
      familyAllowedEmails: "mom@icloud.com",
      relayTokenSigningKey: "relay-signing-key-material",
    });

    expect(deps.jwksClient).toBeInstanceOf(AppleJwksHttpClient);
    expect(deps.allowlistSource).toBeInstanceOf(StaticAllowlistSource);
    expect(deps.signingKeyProvider).toBeInstanceOf(StaticSigningKeyProvider);
    expect(deps.issuer).toBe("https://appleid.apple.com");
    expect(deps.audience).toBe("com.example.family-sync");
    expect(deps.familyId).toBe("family-1");
    expect(deps.tokenTtlSeconds).toBe(3600);
  });
});
