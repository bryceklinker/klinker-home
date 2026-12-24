import { Server } from "../src/server";
import { createTestRelayDependencies } from "./testRelayDependencies";
import type { TestRelayDependenciesOverrides } from "./testRelayDependencies";

export type TestServerHandle = {
  server: Server;
  baseUrl: string;
  client: (path: string, init?: RequestInit) => Promise<Response>;
  stop: () => Promise<void>;
};

export async function startTestServer(
  overrides: TestRelayDependenciesOverrides = {},
): Promise<TestServerHandle> {
  const deps = createTestRelayDependencies(overrides);
  const server = new Server(deps);
  server.listen(0);

  return {
    server,
    baseUrl: server.baseUrl,
    client: (path, init) => fetch(`${server.baseUrl}${path}`, init),
    stop: () => server.stop(true),
  };
}
