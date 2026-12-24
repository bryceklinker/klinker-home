import { z } from "zod";

export const SignInRequestSchema = z.object({
  identityToken: z.string().min(1),
});

export type SignInRequest = z.infer<typeof SignInRequestSchema>;
