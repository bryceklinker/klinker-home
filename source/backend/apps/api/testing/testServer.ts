import { Server } from "../src/server";
import type { TestAuthSettings } from "../src/server";
import { createTestSignInDependencies } from "./testSignInDependencies";
import type {
  TestSignInDependencies,
  TestSignInDependenciesOverrides,
} from "./testSignInDependencies";

export type TestServerHandle = {
  server: Server;
  deps: TestSignInDependencies;
  baseUrl: string;
  client: (path: string, init?: RequestInit) => Promise<Response>;
  stop: () => Promise<void>;
};

export async function startTestServer(
  overrides: TestSignInDependenciesOverrides = {},
  testAuth?: TestAuthSettings,
): Promise<TestServerHandle> {
  const deps = await createTestSignInDependencies(overrides);
  const server = new Server(deps, testAuth);
  server.listen(0);

  return {
    server,
    deps,
    baseUrl: server.baseUrl,
    client: (path, init) => fetch(`${server.baseUrl}${path}`, init),
    stop: () => server.stop(true),
  };
}
