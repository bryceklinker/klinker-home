import { z } from "zod";

export const relayEnvelopeSchema = z.object({
  type: z.string().min(1),
  payload: z.string(),
  timestamp: z.string(),
});

export type RelayEnvelope = z.infer<typeof relayEnvelopeSchema>;
