import { afterEach, describe, expect, it } from "bun:test";
import { jwtVerify } from "jose";
import { FakeAllowlistSource } from "../../testing/fakeAllowlistSource";
import { FakeAppleJwksClient } from "../../testing/fakeAppleJwksClient";
import {
  TEST_AUDIENCE,
  TEST_FAMILY_ID,
  TEST_ISSUER,
} from "../../testing/testSignInDependencies";
import { startTestServer } from "../../testing/testServer";
import type { TestServerHandle } from "../../testing/testServer";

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

function postSignIn(baseUrl: string, body: unknown): Promise<Response> {
  return fetch(`${baseUrl}/auth/sign-in`, {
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
    handle = startTestServer();
    const identityToken = await handle.deps.jwksClient.signToken(
      appleClaimsFor("member@icloud.com"),
    );

    const response = await postSignIn(handle.baseUrl, { identityToken });

    expect(response.status).toBe(200);
    const payload = (await response.json()) as { relayToken: string; expiresAt: string };
    const signingKey = await handle.deps.signingKeyProvider.getSigningKey();
    const { payload: relayClaims } = await jwtVerify(payload.relayToken, signingKey);
    expect(relayClaims.sub).toBe("apple-sub-123");
    expect(relayClaims["familyId"]).toBe(TEST_FAMILY_ID);
    expect(handle.deps.allowlistSource.calls).toEqual(["member@icloud.com"]);
  });

  it("passes each request's own body through intact, independent of prior requests", async () => {
    handle = startTestServer();
    const firstToken = await handle.deps.jwksClient.signToken({
      ...appleClaimsFor("member@icloud.com"),
      sub: "apple-sub-first",
    });
    const secondToken = await handle.deps.jwksClient.signToken({
      ...appleClaimsFor("member@icloud.com"),
      sub: "apple-sub-second",
    });
    const signingKey = await handle.deps.signingKeyProvider.getSigningKey();

    const firstResponse = await postSignIn(handle.baseUrl, { identityToken: firstToken });
    const secondResponse = await postSignIn(handle.baseUrl, {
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
    handle = startTestServer({ allowlistSource: new FakeAllowlistSource([]) });
    const identityToken = await handle.deps.jwksClient.signToken(
      appleClaimsFor("member@icloud.com"),
    );

    const response = await postSignIn(handle.baseUrl, { identityToken });

    expect(response.status).toBe(403);
    expect(await response.text()).toBe("");
  });

  it("returns a generic 403 with an empty body for an identity token with an invalid signature", async () => {
    handle = startTestServer();
    const wrongKeyJwksClient = new FakeAppleJwksClient();
    const identityToken = await wrongKeyJwksClient.signToken(
      appleClaimsFor("member@icloud.com"),
    );

    const response = await postSignIn(handle.baseUrl, { identityToken });

    expect(response.status).toBe(403);
    expect(await response.text()).toBe("");
  });

  it("returns a generic 403 with an empty body when the identityToken field is missing", async () => {
    handle = startTestServer();

    const response = await postSignIn(handle.baseUrl, {});

    expect(response.status).toBe(403);
    expect(await response.text()).toBe("");
  });

  it("returns a generic 403 with an empty body when the identityToken field is not a string", async () => {
    handle = startTestServer();

    const response = await postSignIn(handle.baseUrl, { identityToken: 12345 });

    expect(response.status).toBe(403);
    expect(await response.text()).toBe("");
  });

  it("returns a generic 403 with an empty body for a malformed JSON body", async () => {
    handle = startTestServer();

    const response = await fetch(`${handle.baseUrl}/auth/sign-in`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: "not json",
    });

    expect(response.status).toBe(403);
    expect(await response.text()).toBe("");
  });
});
