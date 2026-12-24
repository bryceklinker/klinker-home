import { Elysia } from "elysia";
import { testSignIn } from "@family-sync/core";
import type { TestAuthSignInDependencies } from "@family-sync/core";
import { TestSignInRequestSchema } from "@family-sync/models";
import { parseJsonBody, rejectResponse, signInResultResponse } from "./sign-in-http";

export type TestAuthControllerDependencies = TestAuthSignInDependencies & {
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
  const input = await parseJsonBody(request, TestSignInRequestSchema);
  if (!input) return rejectResponse();
  const result = await testSignIn(deps, input);
  if (result.ok) deps.log(`test-sign-in issued sub=${input.sub}`);
  return signInResultResponse(result);
}
