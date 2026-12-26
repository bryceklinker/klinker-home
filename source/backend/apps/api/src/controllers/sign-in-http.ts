import type { SignInResult } from "@family-sync/core";
import { SignInResponseSchema } from "@family-sync/models";

export function readJsonBody(request: Request): Promise<unknown> {
  return request.json().catch(() => null);
}

export function signInResultResponse(result: SignInResult): Response {
  if (!result.ok) return rejectResponse();
  const validated = SignInResponseSchema.parse({
    relayToken: result.relayToken,
    expiresAt: result.expiresAt,
  });
  return Response.json(validated);
}

export function rejectResponse(): Response {
  return new Response(null, { status: 403 });
}
