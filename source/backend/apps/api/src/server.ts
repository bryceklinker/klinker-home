import { Elysia } from "elysia";
import { createAuthController } from "./controllers/auth-controller";
import { createTestAuthController } from "./controllers/test-auth-controller";
import type { Logger, SignInDependencies } from "@family-sync/core";

export type TestAuthSettings = { isEnabled: boolean; secret: string };

const TEST_AUTH_DISABLED: TestAuthSettings = { isEnabled: false, secret: "" };
const TEST_AUTH_WARNING =
  "test auth is enabled: /auth/test-sign-in is live, never enable this outside dev";

function buildElysiaApp(
  deps: SignInDependencies,
  testAuth: TestAuthSettings,
  logger: Logger,
) {
  return new Elysia()
    .use(createAuthController(deps))
    .use(buildTestAuthRoutes(deps, testAuth, logger))
    .onError(({ code }) => {
      if (code === "NOT_FOUND") return new Response(null, { status: 404 });
    });
}

function buildTestAuthRoutes(
  deps: SignInDependencies,
  testAuth: TestAuthSettings,
  logger: Logger,
) {
  if (!testAuth.isEnabled) return new Elysia();
  return createTestAuthController({ ...deps, testAuthSecret: testAuth.secret, logger });
}

export class Server {
  private readonly elysia: ReturnType<typeof buildElysiaApp>;
  private readonly isTestAuthEnabled: boolean;
  private resolvedPort: number | null = null;

  constructor(
    deps: SignInDependencies,
    private readonly logger: Logger,
    testAuth: TestAuthSettings = TEST_AUTH_DISABLED,
  ) {
    this.elysia = buildElysiaApp(deps, testAuth, logger);
    this.isTestAuthEnabled = testAuth.isEnabled;
  }

  listen(port: number, hostname: string): void {
    if (this.isTestAuthEnabled)
      this.logger.warn(TEST_AUTH_WARNING, { setting: "ALLOW_TEST_AUTH" });
    this.elysia.listen({ port, hostname }, (server) => {
      this.resolvedPort = requirePort(server);
      this.logger.info("auth-api listening", {
        host: server.hostname,
        port: this.resolvedPort,
      });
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
