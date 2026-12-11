import { Elysia } from "elysia";
import { createSigninHandler } from "./adapters/signinRoute";
import type { AppContext } from "./context";

function buildElysiaApp(context: AppContext) {
  const signinHandler = createSigninHandler(context);
  return new Elysia()
    .post("/auth/signin", ({ request }) => signinHandler(request))
    .onError(({ code }) => {
      if (code === "NOT_FOUND") return new Response(null, { status: 404 });
    });
}

export class Server {
  private readonly elysia: ReturnType<typeof buildElysiaApp>;
  private resolvedPort: number | null = null;

  constructor(context: AppContext) {
    this.elysia = buildElysiaApp(context);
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
