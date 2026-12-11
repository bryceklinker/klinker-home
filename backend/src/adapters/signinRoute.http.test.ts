import { afterEach, describe, expect, it } from "bun:test";
import { jwtVerify } from "jose";
import { TEST_AUDIENCE, TEST_FAMILY_ID, TEST_ISSUER } from "../../testing/testAppContext";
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

describe("POST /auth/signin (real server, real HTTP)", () => {
  let handle: TestServerHandle;

  afterEach(async () => {
    await handle.stop();
  });

  it("routes to the real signin handler and issues a relay token for an allowed, validly signed identity token", async () => {
    handle = startTestServer();
    const identityToken = await handle.context.jwksClient.signToken(
      appleClaimsFor("member@icloud.com"),
    );

    const response = await fetch(`${handle.baseUrl}/auth/signin`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ identityToken }),
    });

    expect(response.status).toBe(200);
    const payload = (await response.json()) as { relayToken: string; expiresAt: string };
    const signingKey = await handle.context.signingKeyProvider.getSigningKey();
    const { payload: relayClaims } = await jwtVerify(payload.relayToken, signingKey);
    expect(relayClaims.sub).toBe("apple-sub-123");
    expect(relayClaims["familyId"]).toBe(TEST_FAMILY_ID);
    expect(handle.context.allowlistSource.calls).toEqual(["member@icloud.com"]);
  });

  it("passes each request's own body through intact, independent of prior requests", async () => {
    handle = startTestServer();
    const firstToken = await handle.context.jwksClient.signToken({
      ...appleClaimsFor("member@icloud.com"),
      sub: "apple-sub-first",
    });
    const secondToken = await handle.context.jwksClient.signToken({
      ...appleClaimsFor("member@icloud.com"),
      sub: "apple-sub-second",
    });
    const signingKey = await handle.context.signingKeyProvider.getSigningKey();

    const firstResponse = await fetch(`${handle.baseUrl}/auth/signin`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ identityToken: firstToken }),
    });
    const secondResponse = await fetch(`${handle.baseUrl}/auth/signin`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ identityToken: secondToken }),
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
});
