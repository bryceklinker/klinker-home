import { z } from "zod";

// Why: the API logs `sub` on its own line and journeys count those lines, so a sub carrying a line
// break or other control character could forge or hide one.
const LOG_SAFE = /^[^\p{Cc}\p{Zl}\p{Zp}]+$/u;

export const testSignInRequestSchema = z.object({
  secret: z.string().min(1),
  sub: z.string().regex(LOG_SAFE),
  email: z.email(),
  ttlSeconds: z.number().int().positive().optional(),
});

export type TestSignInRequest = z.infer<typeof testSignInRequestSchema>;
