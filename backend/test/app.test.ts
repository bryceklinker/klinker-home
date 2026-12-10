import { describe, expect, it } from "bun:test";
import { createApp } from "../src/app";

function request(method: string, path: string): Request {
  return new Request(`https://auth.example.com${path}`, { method });
}

describe("createApp", () => {
  it("routes POST /auth/signin to the provided signin handler", async () => {
    const signinHandler = async () => new Response("signin-response", { status: 200 });
    const app = createApp({ signinHandler });

    const response = await app(request("POST", "/auth/signin"));

    expect(await response.text()).toBe("signin-response");
  });

  it("returns 404 for any other path", async () => {
    const signinHandler = async () => new Response("signin-response", { status: 200 });
    const app = createApp({ signinHandler });

    const response = await app(request("POST", "/unknown"));

    expect(response.status).toBe(404);
  });

  it("returns 404 for GET /auth/signin", async () => {
    const signinHandler = async () => new Response("signin-response", { status: 200 });
    const app = createApp({ signinHandler });

    const response = await app(request("GET", "/auth/signin"));

    expect(response.status).toBe(404);
  });
});
