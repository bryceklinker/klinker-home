import { describe, expect, it } from "bun:test";
import { jwtVerify } from "jose";
import {
  buildRelayTokenClaims,
  signRelayToken,
} from "../../src/domain/relayToken";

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
