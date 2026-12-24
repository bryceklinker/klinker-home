import { describe, expect, it, beforeAll } from "bun:test";
import { SignJWT, exportJWK, generateKeyPair, jwtVerify } from "jose";
import type { JSONWebKeySet, KeyLike } from "jose";
import { signIn } from "./sign-in";
import type { AppleJwksClient } from "../ports/apple-jwks-client";
import type { AllowlistSource } from "../ports/allowlist-source";
import type { SigningKeyProvider } from "../ports/signing-key-provider";
import type { SignInDependencies } from "./sign-in";

const ISSUER = "https://appleid.apple.com";
const AUDIENCE = "com.example.family-sync";
const KEY_ID = "test-key-1";
const RELAY_SIGNING_KEY = new TextEncoder().encode("relay-signing-key-material");

let applePrivateKey: KeyLike;
let appleJwks: JSONWebKeySet;

beforeAll(async () => {
  const keyPair = await generateKeyPair("RS256");
  applePrivateKey = keyPair.privateKey;
  const publicJwk = await exportJWK(keyPair.publicKey);
  appleJwks = { keys: [{ ...publicJwk, kid: KEY_ID, alg: "RS256", use: "sig" }] };
});

async function signAppleToken(
  claimOverrides: Record<string, unknown> = {},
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
    .setProtectedHeader({ alg: "RS256", kid: KEY_ID })
    .sign(applePrivateKey);
}

function buildDeps(
  allowedEmails: readonly string[] = ["member@icloud.com"],
): SignInDependencies {
  const jwksClient: AppleJwksClient = { fetchJwks: async () => appleJwks };
  const allowlistSource: AllowlistSource = {
    isAllowed: async (email) => allowedEmails.includes(email),
  };
  const signingKeyProvider: SigningKeyProvider = {
    getSigningKey: async () => RELAY_SIGNING_KEY,
  };

  return {
    jwksClient,
    allowlistSource,
    signingKeyProvider,
    issuer: ISSUER,
    audience: AUDIENCE,
    familyId: "family-1",
    tokenTtlSeconds: 3600,
    clock: () => new Date("2026-01-01T00:00:00.000Z"),
  };
}

describe("signIn", () => {
  it("issues a relay token for an allowlisted, validly signed identity token", async () => {
    const deps = buildDeps();
    const identityToken = await signAppleToken();

    const result = await signIn(deps, { identityToken });

    expect(result.ok).toBe(true);
    if (!result.ok) throw new Error("expected ok result");
    expect(result.expiresAt).toBe("2026-01-01T01:00:00.000Z");

    const { payload: relayClaims } = await jwtVerify(
      result.relayToken,
      RELAY_SIGNING_KEY,
      {
        currentDate: new Date("2026-01-01T00:00:00.000Z"),
      },
    );
    expect(relayClaims.sub).toBe("apple-sub-123");
    expect(relayClaims["familyId"]).toBe("family-1");
  });

  it("rejects an email not on the allowlist", async () => {
    const deps = buildDeps([]);
    const identityToken = await signAppleToken();

    const result = await signIn(deps, { identityToken });

    expect(result).toEqual({ ok: false });
  });

  it("rejects an identity token with an invalid signature", async () => {
    const deps = buildDeps();
    const otherKeyPair = await generateKeyPair("RS256");
    const identityToken = await new SignJWT({
      sub: "apple-sub-123",
      email: "member@icloud.com",
      iss: ISSUER,
      aud: AUDIENCE,
      exp: Math.floor(Date.now() / 1000) + 3600,
    })
      .setProtectedHeader({ alg: "RS256", kid: KEY_ID })
      .sign(otherKeyPair.privateKey);

    const result = await signIn(deps, { identityToken });

    expect(result).toEqual({ ok: false });
  });

  it("rejects an identity token with the wrong audience", async () => {
    const deps = buildDeps();
    const identityToken = await signAppleToken({ aud: "com.example.someone-else" });

    const result = await signIn(deps, { identityToken });

    expect(result).toEqual({ ok: false });
  });
});
