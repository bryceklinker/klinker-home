import { describe, expect, it } from "bun:test";
import { mockHttpResponse } from "./mock-http-response";

const URL = "https://example.test/resource";

describe("mockHttpResponse", () => {
  it("mocks a GET request with a 200 JSON response by default", async () => {
    mockHttpResponse(URL, { body: { hello: "world" } });

    const response = await fetch(URL);

    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ hello: "world" });
  });

  it("mocks a custom status code", async () => {
    mockHttpResponse(URL, { status: 500 });

    const response = await fetch(URL);

    expect(response.status).toBe(500);
  });

  it("mocks custom response headers", async () => {
    mockHttpResponse(URL, {
      body: { ok: true },
      headers: { "cache-control": "max-age=60" },
    });

    const response = await fetch(URL);

    expect(response.headers.get("cache-control")).toBe("max-age=60");
  });

  it("mocks a non-GET method when specified", async () => {
    mockHttpResponse(URL, { method: "post", body: { created: true }, status: 201 });

    const response = await fetch(URL, { method: "POST" });

    expect(response.status).toBe(201);
    expect(await response.json()).toEqual({ created: true });
  });

  it("delays the response by the configured duration", async () => {
    mockHttpResponse(URL, { body: {}, delayMs: 50 });

    const start = Date.now();
    await fetch(URL);
    const elapsed = Date.now() - start;

    expect(elapsed).toBeGreaterThanOrEqual(45);
  });

  it("does not delay when delayMs is not configured", async () => {
    mockHttpResponse(URL, { body: {} });

    const start = Date.now();
    await fetch(URL);
    const elapsed = Date.now() - start;

    expect(elapsed).toBeLessThan(45);
  });
});
