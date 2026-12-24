import { z } from "zod";

type Env = Readonly<Record<string, string | undefined>>;

function requiredString(name: string) {
  return z.preprocess(
    (value) => (typeof value === "string" ? value : ""),
    z.string().min(1, `${name} is not configured`),
  );
}

const AppSettingsSchema = z.object({
  FAMILY_ID: requiredString("FAMILY_ID"),
  RELAY_TOKEN_SIGNING_KEY: requiredString("RELAY_TOKEN_SIGNING_KEY"),
  WEBPUBSUB_CONNECTION_STRING: requiredString("WEBPUBSUB_CONNECTION_STRING"),
  WEBPUBSUB_HUB_NAME: requiredString("WEBPUBSUB_HUB_NAME"),
  PORT: z.coerce
    .number({ error: "PORT must be a positive integer" })
    .int({ error: "PORT must be a positive integer" })
    .positive({ error: "PORT must be a positive integer" })
    .default(3000),
});

export type AppSettings = z.infer<typeof AppSettingsSchema>;

export function loadAppSettings(env: Env = process.env): AppSettings {
  const result = AppSettingsSchema.safeParse(env);
  if (!result.success) {
    const message = result.error.issues.map((issue) => issue.message).join("; ");
    throw new Error(message);
  }
  return result.data;
}
