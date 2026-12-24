import { Elysia } from "elysia";
import { createWebPubSubController } from "./controllers/web-pub-sub-controller";
import type { Logger, RelayMessageDependencies } from "@family-sync/core";

function buildElysiaApp(deps: RelayMessageDependencies) {
  return new Elysia().use(createWebPubSubController(deps)).onError(({ code }) => {
    if (code === "NOT_FOUND") return new Response(null, { status: 404 });
  });
}

export class Server {
  private readonly elysia: ReturnType<typeof buildElysiaApp>;
  private resolvedPort: number | null = null;

  constructor(
    deps: RelayMessageDependencies,
    private readonly logger: Logger,
  ) {
    this.elysia = buildElysiaApp(deps);
  }

  listen(port: number): void {
    this.elysia.listen({ port }, (server) => {
      this.resolvedPort = requirePort(server);
      this.logger.info("relay listening", { port: this.resolvedPort });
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
