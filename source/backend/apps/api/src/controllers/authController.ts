import { Elysia } from "elysia";
import { signIn } from "@family-sync/core";
import type { SignInDependencies, SignInResult } from "@family-sync/core";
import { SignInRequestSchema, SignInResponseSchema } from "@family-sync/models";

export function createAuthController(deps: SignInDependencies) {
  return new Elysia({ name: "auth-controller" }).post("/auth/sign-in", ({ request }) =>
    handleSignIn(deps, request),
  );
}

async function handleSignIn(
  deps: SignInDependencies,
  request: Request,
): Promise<Response> {
  const input = await parseSignInRequest(request);
  if (!input) return rejectResponse();

  const result = await signIn(deps, input);
  if (!result.ok) return rejectResponse();

  return buildSignInResponse(result);
}

async function parseSignInRequest(request: Request) {
  const body = await request.json().catch(() => null);
  const result = SignInRequestSchema.safeParse(body);
  return result.success ? result.data : null;
}

function buildSignInResponse(result: Extract<SignInResult, { ok: true }>): Response {
  const validated = SignInResponseSchema.parse({
    relayToken: result.relayToken,
    expiresAt: result.expiresAt,
  });
  return Response.json(validated);
}

function rejectResponse(): Response {
  return new Response(null, { status: 403 });
}
