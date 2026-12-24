import { Server } from "../src/server";
import type { TestAuthSettings } from "../src/server";
import { createTestSignInDependencies } from "./testSignInDependencies";
import type {
  TestSignInDependencies,
  TestSignInDependenciesOverrides,
} from "./testSignInDependencies";

export type TestServerHandle = {
  deps: TestSignInDependencies;
  logLines: readonly string[];
  client: (path: string, init?: RequestInit) => Promise<Response>;
  stop: () => Promise<void>;
};

export async function startTestServer(
  overrides: TestSignInDependenciesOverrides = {},
  testAuth?: TestAuthSettings,
): Promise<TestServerHandle> {
  const deps = await createTestSignInDependencies(overrides);
  const logLines: string[] = [];
  const server = new Server(deps, testAuth, (line) => logLines.push(line));
  server.listen(0);

  return {
    deps,
    logLines,
    client: (path, init) => fetch(`${server.baseUrl}${path}`, init),
    stop: () => server.stop(true),
  };
}
