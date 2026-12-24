import { afterEach, beforeEach, describe, expect, it } from "bun:test";
import { createTestRelayDependencies } from "../testing/test-relay-dependencies";
import { FakeLogger } from "@family-sync/core/testing";
import { Server } from "./server";

describe("Server", () => {
  let server: Server;

  let logger: FakeLogger;

  beforeEach(() => {
    logger = new FakeLogger();
    server = new Server(createTestRelayDependencies(), logger);
  });

  afterEach(async () => {
    await server.stop(true);
  });

  function client(path: string, init?: RequestInit): Promise<Response> {
    return fetch(`${server.baseUrl}${path}`, init);
  }

  it("throws from baseUrl before the server has started listening", () => {
    expect(() => server.baseUrl).toThrow("Server has not been started yet");
  });

  it("resolves a real listening baseUrl once started", () => {
    server.listen(0);

    expect(server.baseUrl).toMatch(/^http:\/\/localhost:\d+$/);
  });

  it("logs the port it is listening on", () => {
    server.listen(0);

    expect(logger.entries).toEqual([
      {
        level: "info",
        message: expect.stringMatching(/^relay listening on :\d+$/),
        properties: {},
      },
    ]);
  });

  it("returns 404 with an empty body for an unmatched path", async () => {
    server.listen(0);

    const response = await client("/unknown", { method: "POST" });

    expect(response.status).toBe(404);
    expect(await response.text()).toBe("");
  });

  it("returns 404 with an empty body for GET /webhooks/web-pubsub", async () => {
    server.listen(0);

    const response = await client("/webhooks/web-pubsub", { method: "GET" });

    expect(response.status).toBe(404);
    expect(await response.text()).toBe("");
  });
});
