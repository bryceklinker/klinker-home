import type { SignInResult } from "@family-sync/core";
import { SignInResponseSchema } from "@family-sync/models";
import type { z } from "zod";

export async function parseJsonBody<T>(
  request: Request,
  schema: z.ZodType<T>,
): Promise<T | null> {
  const body = await request.json().catch(() => null);
  const result = schema.safeParse(body);
  return result.success ? result.data : null;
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
