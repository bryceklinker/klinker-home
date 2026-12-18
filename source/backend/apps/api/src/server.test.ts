import { afterEach, beforeEach, describe, expect, it } from "bun:test";
import { createTestSignInDependencies } from "../testing/testSignInDependencies";
import { Server } from "./server";

describe("Server", () => {
  let server: Server;

  beforeEach(async () => {
    server = new Server(await createTestSignInDependencies());
  });

  afterEach(async () => {
    await server.stop(true);
  });

  it("throws from baseUrl before the server has started listening", () => {
    expect(() => server.baseUrl).toThrow("Server has not been started yet");
  });

  it("resolves a real listening baseUrl once started", () => {
    server.listen(0);

    expect(server.baseUrl).toMatch(/^http:\/\/localhost:\d+$/);
  });

  it("returns 404 with an empty body for an unmatched path", async () => {
    server.listen(0);

    const response = await fetch(`${server.baseUrl}/unknown`, { method: "POST" });

    expect(response.status).toBe(404);
    expect(await response.text()).toBe("");
  });

  it("returns 404 with an empty body for GET /auth/sign-in", async () => {
    server.listen(0);

    const response = await fetch(`${server.baseUrl}/auth/sign-in`, { method: "GET" });

    expect(response.status).toBe(404);
    expect(await response.text()).toBe("");
  });
});
