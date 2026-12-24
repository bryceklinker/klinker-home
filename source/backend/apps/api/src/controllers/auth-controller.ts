import { Elysia } from "elysia";
import { signIn } from "@family-sync/core";
import type { SignInDependencies } from "@family-sync/core";
import { parseWithSchema, SignInRequestSchema } from "@family-sync/models";
import { readJsonBody, rejectResponse, signInResultResponse } from "./sign-in-http";

export function createAuthController(deps: SignInDependencies) {
  return new Elysia({ name: "auth-controller" }).post("/auth/sign-in", ({ request }) =>
    handleSignIn(deps, request),
  );
}

async function handleSignIn(
  deps: SignInDependencies,
  request: Request,
): Promise<Response> {
  const parsed = parseWithSchema(SignInRequestSchema, await readJsonBody(request));
  if (!parsed.ok) return rejectResponse();
  const input = parsed.value;
  return signInResultResponse(await signIn(deps, input));
}
