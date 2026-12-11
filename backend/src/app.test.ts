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

  it("returns 404 with an empty body for any other path", async () => {
    const response = await fetch(`http://localhost:${server.port}/unknown`, {
      method: "POST",
    });

    expect(response.status).toBe(404);
    expect(await response.text()).toBe("");
  });

  it("returns 404 with an empty body for GET /auth/signin", async () => {
    const response = await fetch(`http://localhost:${server.port}/auth/signin`, {
      method: "GET",
    });

    expect(response.status).toBe(404);
    expect(await response.text()).toBe("");
  });

  it("passes the real request body through to the signin handler intact", async () => {
    let receivedBody: unknown;
    const app = createApp({
      signinHandler: async (request: Request) => {
        receivedBody = await request.json();
        return new Response(null, { status: 200 });
      },
    });
    const bodyEchoServer = createServer(app, { port: 0 });

    await fetch(`http://localhost:${bodyEchoServer.port}/auth/signin`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ identityToken: "a-real-token" }),
    });

    bodyEchoServer.stop(true);
    expect(receivedBody).toEqual({ identityToken: "a-real-token" });
  });
});
