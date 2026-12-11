import { Server } from "../src/server";
import { createTestAppContext } from "./testAppContext";
import type { TestAppContext, TestAppContextOverrides } from "./testAppContext";

export type TestServerHandle = {
  server: Server;
  context: TestAppContext;
  baseUrl: string;
  stop: () => Promise<void>;
};

export function startTestServer(
  overrides: TestAppContextOverrides = {},
): TestServerHandle {
  const context = createTestAppContext(overrides);
  const server = new Server(context);
  server.listen(0);

  return {
    server,
    context,
    baseUrl: server.baseUrl,
    stop: () => server.stop(true),
  };
}
