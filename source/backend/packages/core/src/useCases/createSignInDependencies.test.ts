import { describe, expect, it } from "bun:test";
import { createSignInDependencies } from "./createSignInDependencies";
import { AppleJwksHttpClient } from "../adapters/appleJwksHttpClient";
import { StaticAllowlistSource } from "../adapters/staticAllowlistSource";
import { StaticSigningKeyProvider } from "../adapters/staticSigningKeyProvider";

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
