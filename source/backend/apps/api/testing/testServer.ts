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
    stop: () => server.stop(true),
  };
}
