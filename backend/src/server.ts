export type FetchHandler = (request: Request) => Promise<Response>;

export type ServerOptions = {
  port?: number;
};

export function createServer(fetchHandler: FetchHandler, options: ServerOptions = {}) {
  return Bun.serve({ port: options.port ?? 0, fetch: fetchHandler });
}
