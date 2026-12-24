import { Elysia } from "elysia";
import { testSignIn } from "@family-sync/core";
import type { SignInResult, TestSignInDependencies } from "@family-sync/core";
import { signInResponseSchema, testSignInRequestSchema } from "@family-sync/models";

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
  const input = await parseTestSignInRequest(request);
  if (!input) return rejectResponse();

  const result = await testSignIn(deps, input);
  if (!result.ok) return rejectResponse();

  return buildSignInResponse(result);
}

async function parseTestSignInRequest(request: Request) {
  const body = await request.json().catch(() => null);
  const result = testSignInRequestSchema.safeParse(body);
  return result.success ? result.data : null;
}

function buildSignInResponse(result: Extract<SignInResult, { ok: true }>): Response {
  const validated = signInResponseSchema.parse({
    relayToken: result.relayToken,
    expiresAt: result.expiresAt,
  });
  return Response.json(validated);
}

function rejectResponse(): Response {
  return new Response(null, { status: 403 });
}
