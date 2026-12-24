import { Elysia } from "elysia";
import { testSignIn } from "@family-sync/core";
import type { TestSignInDependencies } from "@family-sync/core";
import { testSignInRequestSchema } from "@family-sync/models";
import { parseJsonBody, rejectResponse, signInResultResponse } from "./signInHttp";

export function createTestAuthController(deps: TestSignInDependencies) {
  return new Elysia({ name: "test-auth-controller" }).post(
    "/auth/test-sign-in",
    ({ request }) => handleTestSignIn(deps, request),
  );
}

async function handleTestSignIn(
  deps: TestSignInDependencies,
  request: Request,
): Promise<Response> {
  const input = await parseJsonBody(request, testSignInRequestSchema);
  if (!input) return rejectResponse();
  return signInResultResponse(await testSignIn(deps, input));
}
