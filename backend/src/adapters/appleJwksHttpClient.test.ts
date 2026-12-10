import { describe, expect, it } from "bun:test";
import { http, HttpResponse } from "msw";
import { server } from "../../test-setup";
import { createAppleJwksHttpClient } from "./appleJwksHttpClient";

const APPLE_JWKS_URL = "https://appleid.apple.com/auth/keys";
const SAMPLE_JWKS = { keys: [{ kid: "k1", kty: "RSA", alg: "RS256", use: "sig" }] };

function mockJwksEndpoint(cacheControl: string | null, callCounter: { count: number }) {
  server.use(
    http.get(APPLE_JWKS_URL, () => {
      callCounter.count += 1;
      const headers = cacheControl ? { "cache-control": cacheControl } : undefined;
      return HttpResponse.json(SAMPLE_JWKS, { headers });
    }),
  );
}

describe("createAppleJwksHttpClient", () => {
  it("fetches the JWKS from Apple's published endpoint", async () => {
    const callCounter = { count: 0 };
    mockJwksEndpoint(null, callCounter);
    const client = createAppleJwksHttpClient();

    const jwks = await client.fetchJwks();

    expect(jwks).toEqual(SAMPLE_JWKS);
    expect(callCounter.count).toBe(1);
  });

  it("throws when Apple's endpoint responds with a non-OK status", async () => {
    server.use(http.get(APPLE_JWKS_URL, () => new HttpResponse(null, { status: 500 })));
    const client = createAppleJwksHttpClient();

    await expect(client.fetchJwks()).rejects.toThrow();
  });

  it("caches the JWKS for the response's Cache-Control max-age, avoiding a second fetch", async () => {
    const callCounter = { count: 0 };
    mockJwksEndpoint("max-age=3600", callCounter);
    let now = new Date("2026-01-01T00:00:00.000Z");
    const client = createAppleJwksHttpClient(() => now);

    await client.fetchJwks();
    now = new Date(now.getTime() + 1000 * 60);
    await client.fetchJwks();

    expect(callCounter.count).toBe(1);
  });

  it("re-fetches once the cached response's max-age has elapsed", async () => {
    const callCounter = { count: 0 };
    mockJwksEndpoint("max-age=60", callCounter);
    let now = new Date("2026-01-01T00:00:00.000Z");
    const client = createAppleJwksHttpClient(() => now);

    await client.fetchJwks();
    now = new Date(now.getTime() + 1000 * 61);
    await client.fetchJwks();

    expect(callCounter.count).toBe(2);
  });

  it("falls back to the default max-age when Cache-Control is absent", async () => {
    const callCounter = { count: 0 };
    mockJwksEndpoint(null, callCounter);
    let now = new Date("2026-01-01T00:00:00.000Z");
    const client = createAppleJwksHttpClient(() => now);

    await client.fetchJwks();
    now = new Date(now.getTime() + 1000 * 61);
    await client.fetchJwks();

    expect(callCounter.count).toBe(2);
  });
});
