import { Server } from "../src/server";
import type { TestAuthSettings } from "../src/server";
import { createSignInFixtureDependencies } from "./signInFixtureDependencies";
import type {
  SignInFixtureDependencies,
  SignInFixtureDependenciesOverrides,
} from "./signInFixtureDependencies";

export type TestServerHandle = {
  deps: SignInFixtureDependencies;
  logLines: readonly string[];
  client: (path: string, init?: RequestInit) => Promise<Response>;
  stop: () => Promise<void>;
};

export async function startTestServer(
  overrides: SignInFixtureDependenciesOverrides = {},
  testAuth?: TestAuthSettings,
): Promise<TestServerHandle> {
  const deps = await createSignInFixtureDependencies(overrides);
  const logLines: string[] = [];
  const server = new Server(deps, testAuth, (line) => logLines.push(line));
  server.listen(0, "127.0.0.1");

  return {
    deps,
    logLines,
    client: (path, init) => fetch(`${server.baseUrl}${path}`, init),
    stop: () => server.stop(true),
  };
}
