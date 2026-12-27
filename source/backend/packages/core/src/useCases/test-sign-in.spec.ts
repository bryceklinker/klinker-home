import { describe, expect, it } from "bun:test";
import { jwtVerify } from "jose";
import { testSignIn } from "./test-sign-in";
import type { TestAuthSignInDependencies, TestSignInInput } from "./test-sign-in";

const NOW = new Date("2026-01-01T00:00:00.000Z");
const RELAY_SIGNING_KEY = new TextEncoder().encode("relay-signing-key-material");
const TEST_AUTH_SECRET = "test-auth-secret";

function buildDeps(
  allowedEmails: readonly string[] = ["member@icloud.com"],
): TestAuthSignInDependencies {
  return {
    jwksClient: { fetchJwks: async () => ({ keys: [] }) },
    allowlistSource: { isAllowed: async (email) => allowedEmails.includes(email) },
    signingKeyProvider: { getSigningKey: async () => RELAY_SIGNING_KEY },
    issuer: "https://appleid.apple.com",
    audience: "com.example.family-sync",
    familyId: "family-1",
    tokenTtlSeconds: 3600,
    clock: () => NOW,
    testAuthSecret: TEST_AUTH_SECRET,
  };
}

function buildInput(overrides: Partial<TestSignInInput> = {}): TestSignInInput {
  return {
    secret: TEST_AUTH_SECRET,
    sub: "test-sub-1",
    email: " Member@iCloud.com ",
    ...overrides,
  };
}

describe("testSignIn", () => {
  it("issues a relay token for the given sub when the secret matches and the normalized email is allowlisted", async () => {
    const result = await testSignIn(buildDeps(), buildInput());

    if (!result.ok) throw new Error("expected ok result");
    expect(result.expiresAt).toBe("2026-01-01T01:00:00.000Z");
    const { payload } = await jwtVerify(result.relayToken, RELAY_SIGNING_KEY, {
      currentDate: NOW,
    });
    expect(payload.sub).toBe("test-sub-1");
    expect(payload["familyId"]).toBe("family-1");
  });

  it("rejects a secret that does not match the configured one", async () => {
    const result = await testSignIn(buildDeps(), buildInput({ secret: "wrong-secret" }));

    expect(result).toEqual({ ok: false });
  });

  it("rejects an email not on the allowlist", async () => {
    const result = await testSignIn(buildDeps([]), buildInput());

    expect(result).toEqual({ ok: false });
  });

  it("issues a token that expires after ttlSeconds when given", async () => {
    const result = await testSignIn(buildDeps(), buildInput({ ttlSeconds: 5 }));

    if (!result.ok) throw new Error("expected ok result");
    expect(result.expiresAt).toBe("2026-01-01T00:00:05.000Z");
  });

  it("caps the token's expiry at the normal TTL when ttlSeconds exceeds it", async () => {
    const result = await testSignIn(
      buildDeps(),
      buildInput({ ttlSeconds: 3_153_600_000 }),
    );

    if (!result.ok) throw new Error("expected ok result");
    expect(result.expiresAt).toBe("2026-01-01T01:00:00.000Z");
  });
});
