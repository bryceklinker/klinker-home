import { z } from "zod";

type Env = Readonly<Record<string, string | undefined>>;

function requiredString(name: string) {
  return z.preprocess(
    (value) => (typeof value === "string" ? value : ""),
    z.string().min(1, `${name} is not configured`),
  );
}

const AppSettingsSchema = z.object({
  APPLE_AUDIENCE: requiredString("APPLE_AUDIENCE"),
  FAMILY_ID: requiredString("FAMILY_ID"),
  FAMILY_ALLOWED_EMAILS: z.string().default(""),
  RELAY_TOKEN_SIGNING_KEY: requiredString("RELAY_TOKEN_SIGNING_KEY"),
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
