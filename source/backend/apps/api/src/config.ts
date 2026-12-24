import { z } from "zod";

type Env = Readonly<Record<string, string | undefined>>;

function requiredString(name: string) {
  return z.preprocess(
    (value) => (typeof value === "string" ? value : ""),
    z.string().min(1, `${name} is not configured`),
  );
}

const AppSettingsSchema = z
  .object({
    APPLE_AUDIENCE: requiredString("APPLE_AUDIENCE"),
    FAMILY_ID: requiredString("FAMILY_ID"),
    FAMILY_ALLOWED_EMAILS: z.string().default(""),
    RELAY_TOKEN_SIGNING_KEY: requiredString("RELAY_TOKEN_SIGNING_KEY"),
    PORT: z.coerce
      .number({ error: "PORT must be a positive integer" })
      .int({ error: "PORT must be a positive integer" })
      .positive({ error: "PORT must be a positive integer" })
      .default(3000),
    HOST: z.string().min(1, "HOST must not be empty").default("0.0.0.0"),
    ALLOW_TEST_AUTH: z
      .string()
      .optional()
      .transform((value) => value === "true"),
    TEST_AUTH_SECRET: z.string().default(""),
  })
  .refine(
    (settings) => !settings.ALLOW_TEST_AUTH || settings.TEST_AUTH_SECRET.length > 0,
    {
      message: "TEST_AUTH_SECRET is not configured (required when ALLOW_TEST_AUTH=true)",
    },
  );

export type AppSettings = z.infer<typeof AppSettingsSchema>;

export function loadAppSettings(env: Env = process.env): AppSettings {
  const result = AppSettingsSchema.safeParse(env);
  if (!result.success) {
    const message = result.error.issues.map((issue) => issue.message).join("; ");
    throw new Error(message);
  }
  return result.data;
}
