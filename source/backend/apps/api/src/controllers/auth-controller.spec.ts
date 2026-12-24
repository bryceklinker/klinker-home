import { afterEach, describe, expect, it } from "bun:test";
import { jwtVerify } from "jose";
import { StaticAllowlistSource } from "@family-sync/core";
import { createTestAppleKeyPair } from "@family-sync/testing-http";
import {
  TEST_AUDIENCE,
  TEST_FAMILY_ID,
  TEST_ISSUER,
} from "../../testing/test-sign-in-dependencies";
import { startTestServer } from "../../testing/test-server";
import type { TestServerHandle } from "../../testing/test-server";

function appleClaimsFor(email: string) {
  const now = Math.floor(Date.now() / 1000);
  return {
    sub: "apple-sub-123",
    email,
    iss: TEST_ISSUER,
    aud: TEST_AUDIENCE,
    iat: now,
    exp: now + 3600,
  };
}

function postSignIn(handle: TestServerHandle, body: unknown): Promise<Response> {
  return handle.client("/auth/sign-in", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body),
  });
}

describe("POST /auth/sign-in (real server, real HTTP)", () => {
  let handle: TestServerHandle;

  afterEach(async () => {
    await handle.stop();
  });

  it("routes to the real sign-in controller and issues a relay token for an allowed, validly signed identity token", async () => {
    handle = await startTestServer();
    const identityToken = await handle.deps.signToken(
      appleClaimsFor("member@icloud.com"),
    );

    const response = await postSignIn(handle, { identityToken });

    expect(response.status).toBe(200);
    const payload = (await response.json()) as { relayToken: string; expiresAt: string };
    const signingKey = await handle.deps.signingKeyProvider.getSigningKey();
    const { payload: relayClaims } = await jwtVerify(payload.relayToken, signingKey);
    expect(relayClaims.sub).toBe("apple-sub-123");
    expect(relayClaims["familyId"]).toBe(TEST_FAMILY_ID);
  });

  it("logs nothing for a successful sign-in", async () => {
    handle = await startTestServer();
    const identityToken = await handle.deps.signToken(
      appleClaimsFor("member@icloud.com"),
    );
    const entriesBeforeSignIn = [...handle.logger.entries];

    const response = await postSignIn(handle, { identityToken });

    expect(response.status).toBe(200);
    expect(handle.logger.entries).toEqual(entriesBeforeSignIn);
  });

  it("passes each request's own body through intact, independent of prior requests", async () => {
    handle = await startTestServer();
    const firstToken = await handle.deps.signToken({
      ...appleClaimsFor("member@icloud.com"),
      sub: "apple-sub-first",
    });
    const secondToken = await handle.deps.signToken({
      ...appleClaimsFor("member@icloud.com"),
      sub: "apple-sub-second",
    });
    const signingKey = await handle.deps.signingKeyProvider.getSigningKey();

    const firstResponse = await postSignIn(handle, { identityToken: firstToken });
    const secondResponse = await postSignIn(handle, {
      identityToken: secondToken,
    });

    const firstPayload = (await firstResponse.json()) as { relayToken: string };
    const secondPayload = (await secondResponse.json()) as { relayToken: string };
    const { payload: firstClaims } = await jwtVerify(firstPayload.relayToken, signingKey);
    const { payload: secondClaims } = await jwtVerify(
      secondPayload.relayToken,
      signingKey,
    );
    expect(firstClaims.sub).toBe("apple-sub-first");
    expect(secondClaims.sub).toBe("apple-sub-second");
  });

  it("returns a generic 403 with an empty body for an email not on the allowlist", async () => {
    handle = await startTestServer({ allowlistSource: new StaticAllowlistSource("") });
    const identityToken = await handle.deps.signToken(
      appleClaimsFor("member@icloud.com"),
    );

    const response = await postSignIn(handle, { identityToken });

    expect(response.status).toBe(403);
    expect(await response.text()).toBe("");
  });

  it("returns a generic 403 with an empty body for an identity token with an invalid signature", async () => {
    handle = await startTestServer();
    // A second, different key pair -- never mock-served. The real
    // AppleJwksHttpClient still fetches the (mocked) first key pair's JWKS,
    // so real jose verification genuinely fails against this mismatched key.
    const wrongKeyPair = await createTestAppleKeyPair();
    const identityToken = await wrongKeyPair.signToken(
      appleClaimsFor("member@icloud.com"),
    );

    const response = await postSignIn(handle, { identityToken });

    expect(response.status).toBe(403);
    expect(await response.text()).toBe("");
  });

  it("returns a generic 403 with an empty body when the identityToken field is missing", async () => {
    handle = await startTestServer();

    const response = await postSignIn(handle, {});

    expect(response.status).toBe(403);
    expect(await response.text()).toBe("");
  });

  it("returns a generic 403 with an empty body when the identityToken field is not a string", async () => {
    handle = await startTestServer();

    const response = await postSignIn(handle, { identityToken: 12345 });

    expect(response.status).toBe(403);
    expect(await response.text()).toBe("");
  });

  it("returns a generic 403 with an empty body for a malformed JSON body", async () => {
    handle = await startTestServer();

    const response = await handle.client("/auth/sign-in", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: "not json",
    });

    expect(response.status).toBe(403);
    expect(await response.text()).toBe("");
  });
});
