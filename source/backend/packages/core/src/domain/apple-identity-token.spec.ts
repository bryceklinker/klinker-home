import { describe, expect, it, beforeAll } from "bun:test";
import { SignJWT, exportJWK, generateKeyPair } from "jose";
import type { JSONWebKeySet, KeyLike } from "jose";
import { verifyAppleIdentityToken } from "./apple-identity-token";

const ISSUER = "https://appleid.apple.com";
const AUDIENCE = "com.example.family-sync";
const KEY_ID = "test-key-1";

let privateKey: KeyLike;
let jwks: JSONWebKeySet;

async function signToken(
  claimOverrides: Record<string, unknown> = {},
  headerOverrides: Record<string, unknown> = {},
): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  return new SignJWT({
    sub: "apple-sub-123",
    email: "Member@iCloud.com",
    iss: ISSUER,
    aud: AUDIENCE,
    iat: now,
    exp: now + 3600,
    ...claimOverrides,
  })
    .setProtectedHeader({ alg: "RS256", kid: KEY_ID, ...headerOverrides })
    .sign(privateKey);
}

beforeAll(async () => {
  const keyPair = await generateKeyPair("RS256");
  privateKey = keyPair.privateKey;
  const publicJwk = await exportJWK(keyPair.publicKey);
  jwks = { keys: [{ ...publicJwk, kid: KEY_ID, alg: "RS256", use: "sig" }] };
});

describe("verifyAppleIdentityToken", () => {
  it("returns sub and email for a validly signed, matching token", async () => {
    const token = await signToken();

    const result = await verifyAppleIdentityToken(token, jwks, {
      issuer: ISSUER,
      audience: AUDIENCE,
    });

    expect(result).toEqual({ sub: "apple-sub-123", email: "Member@iCloud.com" });
  });

  it("rejects a token signed with a key not in the JWKS", async () => {
    const otherKeyPair = await generateKeyPair("RS256");
    const token = await new SignJWT({
      sub: "apple-sub-123",
      email: "member@icloud.com",
      iss: ISSUER,
      aud: AUDIENCE,
      exp: Math.floor(Date.now() / 1000) + 3600,
    })
      .setProtectedHeader({ alg: "RS256", kid: KEY_ID })
      .sign(otherKeyPair.privateKey);

    const result = await verifyAppleIdentityToken(token, jwks, {
      issuer: ISSUER,
      audience: AUDIENCE,
    });

    expect(result).toBeNull();
  });

  it("rejects a token with the wrong issuer", async () => {
    const token = await signToken({ iss: "https://not-apple.example.com" });

    const result = await verifyAppleIdentityToken(token, jwks, {
      issuer: ISSUER,
      audience: AUDIENCE,
    });

    expect(result).toBeNull();
  });

  it("rejects a token with the wrong audience", async () => {
    const token = await signToken({ aud: "com.example.someone-else" });

    const result = await verifyAppleIdentityToken(token, jwks, {
      issuer: ISSUER,
      audience: AUDIENCE,
    });

    expect(result).toBeNull();
  });

  it("rejects an expired token", async () => {
    const now = Math.floor(Date.now() / 1000);
    const token = await signToken({ iat: now - 7200, exp: now - 3600 });

    const result = await verifyAppleIdentityToken(token, jwks, {
      issuer: ISSUER,
      audience: AUDIENCE,
    });

    expect(result).toBeNull();
  });

  it("rejects a token missing the email claim", async () => {
    const now = Math.floor(Date.now() / 1000);
    const token = await new SignJWT({
      sub: "apple-sub-123",
      iss: ISSUER,
      aud: AUDIENCE,
      iat: now,
      exp: now + 3600,
    })
      .setProtectedHeader({ alg: "RS256", kid: KEY_ID })
      .sign(privateKey);

    const result = await verifyAppleIdentityToken(token, jwks, {
      issuer: ISSUER,
      audience: AUDIENCE,
    });

    expect(result).toBeNull();
  });

  it("rejects a token whose email claim is not a string", async () => {
    const now = Math.floor(Date.now() / 1000);
    const token = await new SignJWT({
      sub: "apple-sub-123",
      email: 12345,
      iss: ISSUER,
      aud: AUDIENCE,
      iat: now,
      exp: now + 3600,
    })
      .setProtectedHeader({ alg: "RS256", kid: KEY_ID })
      .sign(privateKey);

    const result = await verifyAppleIdentityToken(token, jwks, {
      issuer: ISSUER,
      audience: AUDIENCE,
    });

    expect(result).toBeNull();
  });

  it("accepts a token right at the expiry boundary using the injected clock", async () => {
    const now = Math.floor(Date.now() / 1000);
    const token = await signToken({ iat: now, exp: now + 10 });

    const result = await verifyAppleIdentityToken(token, jwks, {
      issuer: ISSUER,
      audience: AUDIENCE,
      now: new Date((now + 5) * 1000),
    });

    expect(result).toEqual({ sub: "apple-sub-123", email: "Member@iCloud.com" });
  });

  it("rejects a token that has expired as of the injected clock", async () => {
    const now = Math.floor(Date.now() / 1000);
    const token = await signToken({ iat: now, exp: now + 10 });

    const result = await verifyAppleIdentityToken(token, jwks, {
      issuer: ISSUER,
      audience: AUDIENCE,
      now: new Date((now + 20) * 1000),
    });

    expect(result).toBeNull();
  });
});
