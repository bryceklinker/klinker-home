import { Elysia } from "elysia";
import { createAuthController } from "./controllers/authController";
import { createTestAuthController } from "./controllers/testAuthController";
import type { SignInDependencies } from "@family-sync/core";

export type TestAuthSettings = { isEnabled: boolean; secret: string };
export type Log = (line: string) => void;

const TEST_AUTH_DISABLED: TestAuthSettings = { isEnabled: false, secret: "" };
const TEST_AUTH_WARNING =
  "WARNING: ALLOW_TEST_AUTH is enabled — /auth/test-sign-in is live. Never enable this outside dev.";

function buildElysiaApp(deps: SignInDependencies, testAuth: TestAuthSettings, log: Log) {
  return new Elysia()
    .use(createAuthController(deps))
    .use(buildTestAuthRoutes(deps, testAuth, log))
    .onError(({ code }) => {
      if (code === "NOT_FOUND") return new Response(null, { status: 404 });
    });
}

function buildTestAuthRoutes(
  deps: SignInDependencies,
  testAuth: TestAuthSettings,
  log: Log,
) {
  if (!testAuth.isEnabled) return new Elysia();
  return createTestAuthController({ ...deps, testAuthSecret: testAuth.secret, log });
}

export class Server {
  private readonly elysia: ReturnType<typeof buildElysiaApp>;
  private readonly isTestAuthEnabled: boolean;
  private resolvedPort: number | null = null;

  constructor(
    deps: SignInDependencies,
    testAuth: TestAuthSettings = TEST_AUTH_DISABLED,
    private readonly log: Log = console.log,
  ) {
    this.elysia = buildElysiaApp(deps, testAuth, log);
    this.isTestAuthEnabled = testAuth.isEnabled;
  }

  listen(port: number, hostname = "0.0.0.0"): void {
    if (this.isTestAuthEnabled) this.log(TEST_AUTH_WARNING);
    this.elysia.listen({ port, hostname }, (server) => {
      this.resolvedPort = requirePort(server);
      this.log(`auth-api listening on ${server.hostname}:${this.resolvedPort}`);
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
