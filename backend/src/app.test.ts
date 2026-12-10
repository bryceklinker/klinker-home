import { afterEach, beforeEach, describe, expect, it } from "bun:test";
import { createApp } from "./app";
import { createServer } from "./server";

describe("createApp", () => {
  let server: ReturnType<typeof createServer>;
  let signinCallCount: number;

  beforeEach(() => {
    signinCallCount = 0;
    const signinHandler = async () => {
      signinCallCount += 1;
      return new Response("signin-response", { status: 200 });
    };
    const app = createApp({ signinHandler });
    server = createServer(app, { port: 0 });
  });

  afterEach(() => {
    server.stop(true);
  });

  it("routes POST /auth/signin to the provided signin handler over a real HTTP request", async () => {
    const response = await fetch(`http://localhost:${server.port}/auth/signin`, {
      method: "POST",
    });

    expect(await response.text()).toBe("signin-response");
    expect(signinCallCount).toBe(1);
  });

  it("returns 404 for any other path", async () => {
    const response = await fetch(`http://localhost:${server.port}/unknown`, {
      method: "POST",
    });

    expect(response.status).toBe(404);
  });

  it("returns 404 for GET /auth/signin", async () => {
    const response = await fetch(`http://localhost:${server.port}/auth/signin`, {
      method: "GET",
    });

    expect(response.status).toBe(404);
  });
});
