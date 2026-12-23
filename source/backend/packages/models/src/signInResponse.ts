import { z } from "zod";

export const signInResponseSchema = z.object({
  relayToken: z.string().min(1),
  expiresAt: z.string().min(1),
});

export type SignInResponse = z.infer<typeof signInResponseSchema>;
