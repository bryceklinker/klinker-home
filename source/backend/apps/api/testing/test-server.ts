import { FakeLogger } from "@family-sync/core/testing";
import { Server } from "../src/server";
import type { TestAuthSettings } from "../src/server";
import { createTestSignInDependencies } from "./test-sign-in-dependencies";
import type {
  TestSignInDependencies,
  TestSignInDependenciesOverrides,
} from "./test-sign-in-dependencies";

export type TestServerHandle = {
  deps: TestSignInDependencies;
  logger: FakeLogger;
  client: (path: string, init?: RequestInit) => Promise<Response>;
  stop: () => Promise<void>;
};

export async function startTestServer(
  overrides: TestSignInDependenciesOverrides = {},
  testAuth?: TestAuthSettings,
): Promise<TestServerHandle> {
  const deps = await createTestSignInDependencies(overrides);
  const logger = new FakeLogger();
  const server = new Server(deps, logger, testAuth);
  server.listen(0, "127.0.0.1");

  return {
    deps,
    logger,
    client: (path, init) => fetch(`${server.baseUrl}${path}`, init),
    stop: () => server.stop(true),
  };
}
