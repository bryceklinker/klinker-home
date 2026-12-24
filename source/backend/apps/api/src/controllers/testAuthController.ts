import { Elysia } from "elysia";
import { testSignIn } from "@family-sync/core";
import type { TestSignInDependencies } from "@family-sync/core";
import { testSignInRequestSchema } from "@family-sync/models";
import { parseJsonBody, rejectResponse, signInResultResponse } from "./signInHttp";

export type TestAuthControllerDependencies = TestSignInDependencies & {
  log: (line: string) => void;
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
  const input = await parseJsonBody(request, testSignInRequestSchema);
  if (!input) return rejectResponse();
  const result = await testSignIn(deps, input);
  if (result.ok) deps.log(`test-sign-in issued sub=${input.sub}`);
  return signInResultResponse(result);
}
