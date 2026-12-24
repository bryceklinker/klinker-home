import { z } from "zod";

// Why: `sub` is written into a log line, so a line break or control character could forge or hide one.
const LOG_SAFE = /^[^\p{Cc}\p{Zl}\p{Zp}]+$/u;

export const TestSignInRequestSchema = z.object({
  secret: z.string().min(1),
  sub: z.string().regex(LOG_SAFE),
  email: z.email(),
  ttlSeconds: z.number().int().positive().optional(),
});

export type TestSignInRequest = z.infer<typeof TestSignInRequestSchema>;
