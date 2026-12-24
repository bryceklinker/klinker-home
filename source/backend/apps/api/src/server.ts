import { Elysia } from "elysia";
import { createAuthController } from "./controllers/authController";
import { createTestAuthController } from "./controllers/testAuthController";
import type { SignInDependencies } from "@family-sync/core";

export type TestAuthSettings = { isEnabled: boolean; secret: string };

const TEST_AUTH_DISABLED: TestAuthSettings = { isEnabled: false, secret: "" };

function buildElysiaApp(deps: SignInDependencies, testAuth: TestAuthSettings) {
  return new Elysia()
    .use(createAuthController(deps))
    .use(buildTestAuthRoutes(deps, testAuth))
    .onError(({ code }) => {
      if (code === "NOT_FOUND") return new Response(null, { status: 404 });
    });
}

function buildTestAuthRoutes(deps: SignInDependencies, testAuth: TestAuthSettings) {
  if (!testAuth.isEnabled) return new Elysia();
  return createTestAuthController({ ...deps, testAuthSecret: testAuth.secret });
}

export class Server {
  private readonly elysia: ReturnType<typeof buildElysiaApp>;
  private resolvedPort: number | null = null;

  constructor(deps: SignInDependencies, testAuth: TestAuthSettings = TEST_AUTH_DISABLED) {
    this.elysia = buildElysiaApp(deps, testAuth);
  }

  listen(port: number): void {
    this.elysia.listen({ port }, (server) => {
      this.resolvedPort = requirePort(server);
      console.log(`auth-api listening on :${this.resolvedPort}`);
    });
  }

  get baseUrl(): string {
    if (this.resolvedPort === null) throw new Error("Server has not been started yet");
    return `http://localhost:${this.resolvedPort}`;
  }

  async stop(closeActiveConnections = true): Promise<void> {
    if (this.resolvedPort === null) return;
    await this.elysia.stop(closeActiveConnections);
    this.resolvedPort = null;
  }
}

function requirePort(server: { port?: number }): number {
  if (server.port === undefined) throw new Error("server is not listening on a port");
  return server.port;
}
