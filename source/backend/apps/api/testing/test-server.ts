import { Server } from "../src/server";
import { createTestSignInDependencies } from "./test-sign-in-dependencies";
import type {
  TestSignInDependencies,
  TestSignInDependenciesOverrides,
} from "./test-sign-in-dependencies";

export type TestServerHandle = {
  server: Server;
  deps: TestSignInDependencies;
  baseUrl: string;
  client: (path: string, init?: RequestInit) => Promise<Response>;
  stop: () => Promise<void>;
};

export async function startTestServer(
  overrides: TestSignInDependenciesOverrides = {},
): Promise<TestServerHandle> {
  const deps = await createTestSignInDependencies(overrides);
  const server = new Server(deps);
  server.listen(0);

  return {
    server,
    deps,
    baseUrl: server.baseUrl,
    client: (path, init) => fetch(`${server.baseUrl}${path}`, init),
    stop: () => server.stop(true),
  };
}
