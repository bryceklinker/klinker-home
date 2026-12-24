import { Elysia } from "elysia";
import { signIn } from "@family-sync/core";
import type { SignInDependencies } from "@family-sync/core";
import { SignInRequestSchema } from "@family-sync/models";
import { parseJsonBody, rejectResponse, signInResultResponse } from "./sign-in-http";

export function createAuthController(deps: SignInDependencies) {
  return new Elysia({ name: "auth-controller" }).post("/auth/sign-in", ({ request }) =>
    handleSignIn(deps, request),
  );
}

async function handleSignIn(
  deps: SignInDependencies,
  request: Request,
): Promise<Response> {
  const input = await parseJsonBody(request, SignInRequestSchema);
  if (!input) return rejectResponse();
  return signInResultResponse(await signIn(deps, input));
}
