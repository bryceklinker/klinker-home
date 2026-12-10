import { describe, expect, it } from "bun:test";
import { createAppleJwksHttpClient } from "../../src/adapters/appleJwksHttpClient";

const SAMPLE_JWKS = { keys: [{ kid: "k1", kty: "RSA", alg: "RS256", use: "sig" }] };

function fakeFetch(response: Response, calls: string[] = []): typeof fetch {
  return (async (input: Parameters<typeof fetch>[0]) => {
    calls.push(String(input));
    return response.clone();
  }) as typeof fetch;
}

describe("createAppleJwksHttpClient", () => {
  it("fetches the JWKS from Apple's published endpoint", async () => {
    const calls: string[] = [];
    const response = new Response(JSON.stringify(SAMPLE_JWKS), { status: 200 });
    const client = createAppleJwksHttpClient(fakeFetch(response, calls));

    const jwks = await client.fetchJwks();

    expect(jwks).toEqual(SAMPLE_JWKS);
    expect(calls).toEqual(["https://appleid.apple.com/auth/keys"]);
  });

  it("throws when Apple's endpoint responds with a non-OK status", async () => {
    const response = new Response("", { status: 500 });
    const client = createAppleJwksHttpClient(fakeFetch(response));

    await expect(client.fetchJwks()).rejects.toThrow();
  });

  it("caches the JWKS for the response's Cache-Control max-age, avoiding a second fetch", async () => {
    const calls: string[] = [];
    const response = new Response(JSON.stringify(SAMPLE_JWKS), {
      status: 200,
      headers: { "cache-control": "max-age=3600" },
    });
    let now = new Date("2026-01-01T00:00:00.000Z");
    const client = createAppleJwksHttpClient(fakeFetch(response, calls), () => now);

    await client.fetchJwks();
    now = new Date(now.getTime() + 1000 * 60);
    await client.fetchJwks();

    expect(calls.length).toBe(1);
  });

  it("re-fetches once the cached response's max-age has elapsed", async () => {
    const calls: string[] = [];
    const response = new Response(JSON.stringify(SAMPLE_JWKS), {
      status: 200,
      headers: { "cache-control": "max-age=60" },
    });
    let now = new Date("2026-01-01T00:00:00.000Z");
    const client = createAppleJwksHttpClient(fakeFetch(response, calls), () => now);

    await client.fetchJwks();
    now = new Date(now.getTime() + 1000 * 61);
    await client.fetchJwks();

    expect(calls.length).toBe(2);
  });
});
