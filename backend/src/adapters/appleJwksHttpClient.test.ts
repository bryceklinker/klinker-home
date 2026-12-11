import { describe, expect, it } from "bun:test";
import { http, HttpResponse } from "msw";
import { server } from "../../test-setup";
import { AppleJwksHttpClient, parseMaxAge } from "./appleJwksHttpClient";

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

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

describe("AppleJwksHttpClient", () => {
  it("fetches the JWKS from Apple's published endpoint", async () => {
    const callCounter = { count: 0 };
    mockJwksEndpoint(null, callCounter);
    const client = new AppleJwksHttpClient();

    const jwks = await client.fetchJwks();

    expect(jwks).toEqual(SAMPLE_JWKS);
    expect(callCounter.count).toBe(1);
  });

  it("throws when Apple's endpoint responds with a non-OK status", async () => {
    server.use(http.get(APPLE_JWKS_URL, () => new HttpResponse(null, { status: 500 })));
    const client = new AppleJwksHttpClient();

    await expect(client.fetchJwks()).rejects.toThrow();
  });

  it("caches the JWKS for the response's Cache-Control max-age, avoiding a second fetch", async () => {
    const callCounter = { count: 0 };
    mockJwksEndpoint("max-age=3600", callCounter);
    const client = new AppleJwksHttpClient();

    await client.fetchJwks();
    await client.fetchJwks();

    expect(callCounter.count).toBe(1);
  });

  it("re-fetches once the cached response's max-age has elapsed", async () => {
    const callCounter = { count: 0 };
    mockJwksEndpoint("max-age=1", callCounter);
    const client = new AppleJwksHttpClient();

    await client.fetchJwks();
    await sleep(1050);
    await client.fetchJwks();

    expect(callCounter.count).toBe(2);
  });

  it("falls back to a positive default TTL (rather than re-fetching every call) when Cache-Control is absent", async () => {
    const callCounter = { count: 0 };
    mockJwksEndpoint(null, callCounter);
    const client = new AppleJwksHttpClient();

    await client.fetchJwks();
    await client.fetchJwks();

    expect(callCounter.count).toBe(1);
  });
});

describe("parseMaxAge", () => {
  it("defaults to 60 seconds when Cache-Control is absent", () => {
    expect(parseMaxAge(null)).toBe(60);
  });

  it("parses the max-age directive's numeric value", () => {
    expect(parseMaxAge("max-age=3600")).toBe(3600);
  });

  it("defaults to 60 seconds when Cache-Control has no max-age directive", () => {
    expect(parseMaxAge("no-cache")).toBe(60);
  });
});
