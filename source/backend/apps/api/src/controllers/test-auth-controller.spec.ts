import { afterEach, describe, expect, it } from "bun:test";
import { jwtVerify } from "jose";
import { StaticAllowlistSource } from "@family-sync/core";
import {
  TEST_FAMILY_ID,
  TEST_TOKEN_TTL_SECONDS,
} from "../../testing/test-sign-in-dependencies";
import { startTestServer } from "../../testing/test-server";
import type { TestServerHandle } from "../../testing/test-server";

const TEST_AUTH_SECRET = "test-auth-secret";
const TEST_AUTH_ENABLED = { isEnabled: true, secret: TEST_AUTH_SECRET };

function validBody(overrides: Record<string, unknown> = {}) {
  return {
    secret: TEST_AUTH_SECRET,
    sub: "test-sub-1",
    email: "member@icloud.com",
    ...overrides,
  };
}

function postTestSignIn(handle: TestServerHandle, body: unknown): Promise<Response> {
  return handle.client("/auth/test-sign-in", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body),
  });
}

async function expectEmpty403(response: Response): Promise<void> {
  expect(response.status).toBe(403);
  expect(await response.text()).toBe("");
}

describe("POST /auth/test-sign-in (real server, real HTTP)", () => {
  let handle: TestServerHandle;

  afterEach(async () => {
    await handle.stop();
  });

  it("returns 404 with an empty body when test auth is disabled", async () => {
    handle = await startTestServer();

    const response = await postTestSignIn(handle, validBody());

    expect(response.status).toBe(404);
    expect(await response.text()).toBe("");
  });

  it("issues a relay token for the given sub when the secret matches and the email is allowlisted", async () => {
    handle = await startTestServer({}, TEST_AUTH_ENABLED);

    const response = await postTestSignIn(handle, validBody());

    expect(response.status).toBe(200);
    const payload = (await response.json()) as { relayToken: string; expiresAt: string };
    const signingKey = await handle.deps.signingKeyProvider.getSigningKey();
    const { payload: relayClaims } = await jwtVerify(payload.relayToken, signingKey);
    expect(relayClaims.sub).toBe("test-sub-1");
    expect(relayClaims["familyId"]).toBe(TEST_FAMILY_ID);
    expect(relayClaims.exp).toBe(Math.floor(Date.parse(payload.expiresAt) / 1000));
  });

  it("honours ttlSeconds for the issued token's expiry", async () => {
    handle = await startTestServer({}, TEST_AUTH_ENABLED);
    const before = Date.now();

    const response = await postTestSignIn(handle, validBody({ ttlSeconds: 5 }));

    const payload = (await response.json()) as { expiresAt: string };
    const lifetimeMs = Date.parse(payload.expiresAt) - before;
    expect(lifetimeMs).toBeGreaterThan(3000);
    expect(lifetimeMs).toBeLessThanOrEqual(6000);
  });

  it("caps the issued token's expiry at the normal TTL when ttlSeconds exceeds it", async () => {
    handle = await startTestServer({}, TEST_AUTH_ENABLED);
    const before = Date.now();

    const response = await postTestSignIn(
      handle,
      validBody({ ttlSeconds: 3_153_600_000 }),
    );

    const payload = (await response.json()) as { expiresAt: string };
    const lifetimeMs = Date.parse(payload.expiresAt) - before;
    expect(lifetimeMs).toBeLessThanOrEqual((TEST_TOKEN_TTL_SECONDS + 1) * 1000);
  });

  it("logs exactly one issued line naming only the sub on a successful sign-in", async () => {
    handle = await startTestServer({}, TEST_AUTH_ENABLED);

    const response = await postTestSignIn(handle, validBody());

    const { relayToken } = (await response.json()) as { relayToken: string };
    const issuedEntries = handle.logger.entries.filter((entry) =>
      entry.message.startsWith("test-sign-in"),
    );
    expect(issuedEntries).toEqual([
      {
        level: "info",
        message: "test-sign-in issued",
        properties: { sub: "test-sub-1" },
      },
    ]);
    const allLogs = JSON.stringify(handle.logger.entries);
    expect(allLogs).not.toContain(TEST_AUTH_SECRET);
    expect(allLogs).not.toContain("member@icloud.com");
    expect(allLogs).not.toContain(relayToken);
  });

  it("logs no issued line when the sign-in is rejected", async () => {
    handle = await startTestServer({}, TEST_AUTH_ENABLED);

    await postTestSignIn(handle, validBody({ secret: "wrong-secret" }));

    expect(
      handle.logger.entries.filter((entry) => entry.message.startsWith("test-sign-in")),
    ).toEqual([]);
  });

  it("returns a generic 403 with an empty body for a wrong secret", async () => {
    handle = await startTestServer({}, TEST_AUTH_ENABLED);

    const response = await postTestSignIn(handle, validBody({ secret: "wrong-secret" }));

    await expectEmpty403(response);
  });

  it("returns a generic 403 with an empty body for an email not on the allowlist", async () => {
    handle = await startTestServer(
      { allowlistSource: new StaticAllowlistSource("") },
      TEST_AUTH_ENABLED,
    );

    const response = await postTestSignIn(handle, validBody());

    await expectEmpty403(response);
  });

  it("returns a generic 403 with an empty body for a body that fails validation", async () => {
    handle = await startTestServer({}, TEST_AUTH_ENABLED);

    const response = await postTestSignIn(handle, validBody({ email: "not-an-email" }));

    await expectEmpty403(response);
  });

  it("returns a generic 403 with an empty body for a malformed JSON body", async () => {
    handle = await startTestServer({}, TEST_AUTH_ENABLED);

    const response = await handle.client("/auth/test-sign-in", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: "not json",
    });

    await expectEmpty403(response);
  });
});
