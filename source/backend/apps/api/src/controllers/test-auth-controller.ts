import { Elysia } from "elysia";
import { testSignIn } from "@family-sync/core";
import type { Logger, TestAuthSignInDependencies } from "@family-sync/core";
import { parseWithSchema, TestSignInRequestSchema } from "@family-sync/models";
import { readJsonBody, rejectResponse, signInResultResponse } from "./sign-in-http";

export type TestAuthControllerDependencies = TestAuthSignInDependencies & {
  logger: Logger;
};

export function createTestAuthController(deps: TestAuthControllerDependencies) {
  return new Elysia({ name: "test-auth-controller" }).post(
    "/auth/test-sign-in",
    ({ request }) => handleTestSignIn(deps, request),
  );
}

async function handleTestSignIn(
  deps: TestAuthControllerDependencies,
  request: Request,
): Promise<Response> {
  const parsed = parseWithSchema(TestSignInRequestSchema, await readJsonBody(request));
  if (!parsed.ok) return rejectResponse();
  const input = parsed.value;
  const result = await testSignIn(deps, input);
  if (result.ok) deps.logger.info(`test-sign-in issued sub=${input.sub}`);
  return signInResultResponse(result);
}
