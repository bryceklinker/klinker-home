import { afterEach, beforeEach, describe, expect, it } from "bun:test";
import { createApp } from "./app";

function requirePort(server: { port?: number }): number {
  if (server.port === undefined) throw new Error("server is not listening on a port");
  return server.port;
}

describe("createApp", () => {
  let app: ReturnType<typeof createApp>;
  let port: number;
  let signinCallCount: number;

  beforeEach(() => {
    signinCallCount = 0;
    const signinHandler = async () => {
      signinCallCount += 1;
      return new Response("signin-response", { status: 200 });
    };
    app = createApp({ signinHandler });
    app.listen({ port: 0 }, (server) => {
      port = requirePort(server);
    });
  });

  afterEach(async () => {
    await app.stop(true);
  });

  it("routes POST /auth/signin to the provided signin handler over a real HTTP request", async () => {
    const response = await fetch(`http://localhost:${port}/auth/signin`, {
      method: "POST",
    });

    expect(await response.text()).toBe("signin-response");
    expect(signinCallCount).toBe(1);
  });

  it("returns 404 with an empty body for any other path", async () => {
    const response = await fetch(`http://localhost:${port}/unknown`, {
      method: "POST",
    });

    expect(response.status).toBe(404);
    expect(await response.text()).toBe("");
  });

  it("returns 404 with an empty body for GET /auth/signin", async () => {
    const response = await fetch(`http://localhost:${port}/auth/signin`, {
      method: "GET",
    });

    expect(response.status).toBe(404);
    expect(await response.text()).toBe("");
  });

  it("passes the real request body through to the signin handler intact", async () => {
    let receivedBody: unknown;
    let bodyEchoPort = 0;
    const bodyEchoApp = createApp({
      signinHandler: async (request: Request) => {
        receivedBody = await request.json();
        return new Response(null, { status: 200 });
      },
    });
    bodyEchoApp.listen({ port: 0 }, (server) => {
      bodyEchoPort = requirePort(server);
    });

    await fetch(`http://localhost:${bodyEchoPort}/auth/signin`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ identityToken: "a-real-token" }),
    });

    await bodyEchoApp.stop(true);
    expect(receivedBody).toEqual({ identityToken: "a-real-token" });
  });
});
