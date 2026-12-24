import { afterEach, beforeEach, describe, expect, it } from "bun:test";
import { createSignInFixtureDependencies } from "../testing/signInFixtureDependencies";
import { Server } from "./server";
import { startTestServer } from "../testing/testServer";
import type { TestServerHandle } from "../testing/testServer";

describe("Server", () => {
  let server: Server;

  beforeEach(async () => {
    server = new Server(await createSignInFixtureDependencies());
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

  describe("bind address", () => {
    async function listenCapturingLog(...hostname: [] | [string]): Promise<string[]> {
      const lines: string[] = [];
      server = new Server(await createSignInFixtureDependencies(), undefined, (line) =>
        lines.push(line),
      );
      server.listen(0, ...hostname);
      return lines;
    }

    it("binds to the given hostname", async () => {
      const lines = await listenCapturingLog("127.0.0.1");

      expect(lines).toEqual([
        expect.stringMatching(/^auth-api listening on 127\.0\.0\.1:\d+$/),
      ]);
    });

    it("binds to every interface when no hostname is given", async () => {
      const lines = await listenCapturingLog();

      expect(lines).toEqual([
        expect.stringMatching(/^auth-api listening on 0\.0\.0\.0:\d+$/),
      ]);
    });
  });

  it("returns 404 with an empty body for an unmatched path", async () => {
    server.listen(0);

    const response = await client("/unknown", { method: "POST" });

    expect(response.status).toBe(404);
    expect(await response.text()).toBe("");
  });

  it("returns 404 with an empty body for GET /auth/sign-in", async () => {
    server.listen(0);

    const response = await client("/auth/sign-in", { method: "GET" });

    expect(response.status).toBe(404);
    expect(await response.text()).toBe("");
  });

  describe("test auth startup warning", () => {
    const TEST_AUTH_WARNING =
      "WARNING: ALLOW_TEST_AUTH is enabled — /auth/test-sign-in is live. Never enable this outside dev.";
    let handle: TestServerHandle;

    afterEach(async () => {
      await handle.stop();
    });

    it("logs a one-line warning when started with test auth enabled", async () => {
      handle = await startTestServer({}, { isEnabled: true, secret: "test-auth-secret" });

      expect(handle.logLines).toContain(TEST_AUTH_WARNING);
    });

    it("logs no warning when started with test auth disabled", async () => {
      handle = await startTestServer();

      expect(handle.logLines).not.toContain(TEST_AUTH_WARNING);
    });
  });
});
