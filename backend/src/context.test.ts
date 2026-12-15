import { describe, expect, it } from "bun:test";
import { createAppContext } from "./context";
import { AppleJwksHttpClient } from "./adapters/appleJwksHttpClient";
import { StaticAllowlistSource } from "./adapters/staticAllowlistSource";
import { StaticSigningKeyProvider } from "./adapters/staticSigningKeyProvider";
import type { AppSettings } from "./config";

const VALID_SETTINGS: AppSettings = {
  APPLE_AUDIENCE: "com.example.family-sync",
  FAMILY_ID: "family-1",
  FAMILY_ALLOWED_EMAILS: "mom@icloud.com",
  RELAY_TOKEN_SIGNING_KEY: "relay-signing-key-material",
  PORT: 3000,
};

describe("createAppContext", () => {
  it("wires the real adapters and config from already-validated settings", () => {
    const context = createAppContext(VALID_SETTINGS);

    expect(context.jwksClient).toBeInstanceOf(AppleJwksHttpClient);
    expect(context.allowlistSource).toBeInstanceOf(StaticAllowlistSource);
    expect(context.signingKeyProvider).toBeInstanceOf(StaticSigningKeyProvider);
    expect(context.issuer).toBe("https://appleid.apple.com");
    expect(context.audience).toBe("com.example.family-sync");
    expect(context.familyId).toBe("family-1");
    expect(context.tokenTtlSeconds).toBe(3600);
  });
});
