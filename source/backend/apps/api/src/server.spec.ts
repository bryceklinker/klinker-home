import { afterEach, beforeEach, describe, expect, it } from "bun:test";
import { createTestSignInDependencies } from "../testing/test-sign-in-dependencies";
import { FakeLogger } from "@family-sync/core/testing";
import { Server } from "./server";
import { startTestServer } from "../testing/test-server";
import type { TestServerHandle } from "../testing/test-server";

describe("Server", () => {
  let server: Server;

  beforeEach(async () => {
    server = new Server(await createTestSignInDependencies(), new FakeLogger());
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
    server.listen(0, "127.0.0.1");

    expect(server.baseUrl).toMatch(/^http:\/\/localhost:\d+$/);
  });

  it("binds to the given hostname", async () => {
    const logger = new FakeLogger();
    server = new Server(await createTestSignInDependencies(), logger);
    server.listen(0, "127.0.0.1");

    expect(logger.entries).toEqual([
      {
        level: "info",
        message: "auth-api listening",
        properties: { host: "127.0.0.1", port: expect.any(Number) },
      },
    ]);
  });

  it("returns 404 with an empty body for an unmatched path", async () => {
    server.listen(0, "127.0.0.1");

    const response = await client("/unknown", { method: "POST" });

    expect(response.status).toBe(404);
    expect(await response.text()).toBe("");
  });

  it("returns 404 with an empty body for GET /auth/sign-in", async () => {
    server.listen(0, "127.0.0.1");

    const response = await client("/auth/sign-in", { method: "GET" });

    expect(response.status).toBe(404);
    expect(await response.text()).toBe("");
  });

  describe("test auth startup warning", () => {
    const TEST_AUTH_WARNING =
      "test auth is enabled: /auth/test-sign-in is live, never enable this outside dev";
    let handle: TestServerHandle;

    afterEach(async () => {
      await handle.stop();
    });

    it("logs a one-line warning when started with test auth enabled", async () => {
      handle = await startTestServer({}, { isEnabled: true, secret: "test-auth-secret" });

      expect(handle.logger.entries).toContainEqual({
        level: "warn",
        message: TEST_AUTH_WARNING,
        properties: { setting: "ALLOW_TEST_AUTH" },
      });
    });

    it("logs no warning when started with test auth disabled", async () => {
      handle = await startTestServer();

      expect(handle.logger.entries.map((entry) => entry.message)).not.toContain(
        TEST_AUTH_WARNING,
      );
    });
  });
});
