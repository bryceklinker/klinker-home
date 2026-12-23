import { z } from "zod";

export const signInRequestSchema = z.object({
  identityToken: z.string().min(1),
});

export type SignInRequest = z.infer<typeof signInRequestSchema>;
