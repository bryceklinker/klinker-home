import { Server } from "../src/server";
import { createTestSignInDependencies } from "./testSignInDependencies";
import type {
  TestSignInDependencies,
  TestSignInDependenciesOverrides,
} from "./testSignInDependencies";

export type TestServerHandle = {
  server: Server;
  deps: TestSignInDependencies;
  baseUrl: string;
  stop: () => Promise<void>;
};

export function startTestServer(
  overrides: TestSignInDependenciesOverrides = {},
): TestServerHandle {
  const deps = createTestSignInDependencies(overrides);
  const server = new Server(deps);
  server.listen(0);

  return {
    server,
    deps,
    baseUrl: server.baseUrl,
    stop: () => server.stop(true),
  };
}
