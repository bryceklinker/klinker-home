import { z } from "zod";

export const testSignInRequestSchema = z.object({
  secret: z.string().min(1),
  sub: z.string().min(1),
  email: z.email(),
  ttlSeconds: z.number().int().positive().optional(),
});

export type TestSignInRequest = z.infer<typeof testSignInRequestSchema>;
