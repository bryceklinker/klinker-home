import { describe, expect, it, beforeAll } from "bun:test";
import { SignJWT, exportJWK, generateKeyPair, jwtVerify } from "jose";
import type { JSONWebKeySet, KeyLike } from "jose";
import { createSigninHandler } from "./signinRoute";
import type { AppleJwksClient } from "../ports/AppleJwksClient";
import type { AllowlistSource } from "../ports/AllowlistSource";
import type { SigningKeyProvider } from "../ports/SigningKeyProvider";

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

function postSignin(body: unknown): Request {
  return new Request("https://auth.example.com/auth/signin", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body),
  });
}

function buildHandler(allowedEmails: readonly string[] = ["member@icloud.com"]) {
  const jwksClient: AppleJwksClient = { fetchJwks: async () => appleJwks };
  const allowlistSource: AllowlistSource = {
    isAllowed: async (email) => allowedEmails.includes(email),
  };
  const signingKeyProvider: SigningKeyProvider = {
    getSigningKey: async () => RELAY_SIGNING_KEY,
  };

  return createSigninHandler({
    jwksClient,
    allowlistSource,
    signingKeyProvider,
    issuer: ISSUER,
    audience: AUDIENCE,
    familyId: "family-1",
    tokenTtlSeconds: 3600,
    clock: () => new Date("2026-01-01T00:00:00.000Z"),
  });
}

describe("signin handler", () => {
  it("issues a relay token for an allowlisted, validly signed identity token", async () => {
    const handler = buildHandler();
    const identityToken = await signAppleToken();

    const response = await handler(postSignin({ identityToken }));

    expect(response.status).toBe(200);
    const payload = (await response.json()) as { relayToken: string; expiresAt: string };
    expect(payload.expiresAt).toBe("2026-01-01T01:00:00.000Z");

    const { payload: relayClaims } = await jwtVerify(
      payload.relayToken,
      RELAY_SIGNING_KEY,
      {
        currentDate: new Date("2026-01-01T00:00:00.000Z"),
      },
    );
    expect(relayClaims.sub).toBe("apple-sub-123");
    expect(relayClaims["familyId"]).toBe("family-1");
  });

  it("returns a generic 403 with no body for an email not on the allowlist", async () => {
    const handler = buildHandler([]);
    const identityToken = await signAppleToken();

    const response = await handler(postSignin({ identityToken }));

    expect(response.status).toBe(403);
    expect(await response.text()).toBe("");
  });

  it("returns a generic 403 for an invalid signature", async () => {
    const handler = buildHandler();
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

    const response = await handler(postSignin({ identityToken }));

    expect(response.status).toBe(403);
    expect(await response.text()).toBe("");
  });

  it("returns a generic 403 when the identityToken field is missing", async () => {
    const handler = buildHandler();

    const response = await handler(postSignin({}));

    expect(response.status).toBe(403);
    expect(await response.text()).toBe("");
  });

  it("returns a generic 403 when the identityToken field is not a string", async () => {
    const handler = buildHandler();

    const response = await handler(postSignin({ identityToken: 12345 }));

    expect(response.status).toBe(403);
    expect(await response.text()).toBe("");
  });

  it("returns a generic 403 for a malformed JSON body", async () => {
    const handler = buildHandler();
    const request = new Request("https://auth.example.com/auth/signin", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: "not json",
    });

    const response = await handler(request);

    expect(response.status).toBe(403);
    expect(await response.text()).toBe("");
  });
});
