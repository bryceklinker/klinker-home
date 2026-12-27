import { FakeLogger } from "@family-sync/core/testing";
import { Server } from "../src/server";
import { createTestRelayDependencies } from "./test-relay-dependencies";
import type { TestRelayDependenciesOverrides } from "./test-relay-dependencies";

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
  const server = new Server(deps, new FakeLogger());
  server.listen(0);

  return {
    server,
    baseUrl: server.baseUrl,
    client: (path, init) => fetch(`${server.baseUrl}${path}`, init),
    stop: () => server.stop(true),
  };
}
