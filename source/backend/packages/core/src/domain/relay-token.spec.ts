import { describe, expect, it } from "bun:test";
import { SignJWT, jwtVerify } from "jose";
import { buildRelayTokenClaims, signRelayToken, verifyRelayToken } from "./relay-token";

describe("buildRelayTokenClaims", () => {
  it("builds claims with sub, familyId, and an exp ttlSeconds in the future", () => {
    const now = new Date("2026-01-01T00:00:00.000Z");
    const claims = buildRelayTokenClaims("apple-sub-123", "family-1", now, 3600);

    expect(claims).toEqual({
      sub: "apple-sub-123",
      familyId: "family-1",
      exp: Math.floor(now.getTime() / 1000) + 3600,
    });
  });
});

describe("signRelayToken", () => {
  const signingKey = new TextEncoder().encode("test-signing-key-material");

  it("produces a JWT whose verified payload carries sub, familyId, and exp", async () => {
    const claims = {
      sub: "apple-sub-123",
      familyId: "family-1",
      exp: Math.floor(Date.now() / 1000) + 3600,
    };

    const token = await signRelayToken(claims, signingKey);
    const { payload } = await jwtVerify(token, signingKey);

    expect(payload.sub).toBe(claims.sub);
    expect(payload["familyId"]).toBe(claims.familyId);
    expect(payload.exp).toBe(claims.exp);
  });

  it("fails verification against a different signing key", async () => {
    const claims = {
      sub: "apple-sub-123",
      familyId: "family-1",
      exp: Math.floor(Date.now() / 1000) + 3600,
    };
    const wrongKey = new TextEncoder().encode("a-different-key-material");

    const token = await signRelayToken(claims, signingKey);

    await expect(jwtVerify(token, wrongKey)).rejects.toThrow();
  });
});

describe("verifyRelayToken", () => {
  const signingKey = new TextEncoder().encode("test-signing-key-material");

  it("returns sub/familyId/exp for a validly signed, unexpired token", async () => {
    const now = new Date("2026-01-01T00:00:00.000Z");
    const claims = buildRelayTokenClaims("apple-sub-123", "family-1", now, 3600);
    const token = await signRelayToken(claims, signingKey);

    const result = await verifyRelayToken(token, signingKey, now);

    expect(result).toEqual(claims);
  });

  it("returns null for a token signed with a different key", async () => {
    const now = new Date("2026-01-01T00:00:00.000Z");
    const claims = buildRelayTokenClaims("apple-sub-123", "family-1", now, 3600);
    const token = await signRelayToken(claims, signingKey);
    const wrongKey = new TextEncoder().encode("a-different-key-material");

    const result = await verifyRelayToken(token, wrongKey, now);

    expect(result).toBeNull();
  });

  it("returns null for an expired token", async () => {
    const issuedAt = new Date("2026-01-01T00:00:00.000Z");
    const claims = buildRelayTokenClaims("apple-sub-123", "family-1", issuedAt, 3600);
    const token = await signRelayToken(claims, signingKey);
    const afterExpiry = new Date("2026-01-01T01:00:01.000Z");

    const result = await verifyRelayToken(token, signingKey, afterExpiry);

    expect(result).toBeNull();
  });

  it("returns null when the token is missing the familyId claim", async () => {
    const now = new Date("2026-01-01T00:00:00.000Z");
    const token = await new SignJWT({
      sub: "apple-sub-123",
      exp: Math.floor(now.getTime() / 1000) + 3600,
    })
      .setProtectedHeader({ alg: "HS256" })
      .sign(signingKey);

    const result = await verifyRelayToken(token, signingKey, now);

    expect(result).toBeNull();
  });

  it("returns null for a malformed token string", async () => {
    const result = await verifyRelayToken("not-a-jwt", signingKey, new Date());

    expect(result).toBeNull();
  });

  it("returns null for a token signed with a different algorithm using the same key material", async () => {
    const now = new Date("2026-01-01T00:00:00.000Z");
    const token = await new SignJWT({
      sub: "apple-sub-123",
      familyId: "family-1",
      exp: Math.floor(now.getTime() / 1000) + 3600,
    })
      .setProtectedHeader({ alg: "HS384" })
      .sign(signingKey);

    const result = await verifyRelayToken(token, signingKey, now);

    expect(result).toBeNull();
  });
});
