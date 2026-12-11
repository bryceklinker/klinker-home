import { AppleJwksHttpClient } from "./adapters/appleJwksHttpClient";
import { EnvAllowlistSource } from "./adapters/envAllowlistSource";
import { EnvSigningKeyProvider } from "./adapters/envSigningKeyProvider";
import type { AllowlistSource } from "./ports/AllowlistSource";
import type { AppleJwksClient } from "./ports/AppleJwksClient";
import type { SigningKeyProvider } from "./ports/SigningKeyProvider";

const APPLE_ISSUER = "https://appleid.apple.com";
const RELAY_TOKEN_TTL_SECONDS = 3600;

export type AppContext = {
  jwksClient: AppleJwksClient;
  allowlistSource: AllowlistSource;
  signingKeyProvider: SigningKeyProvider;
  issuer: string;
  audience: string;
  familyId: string;
  tokenTtlSeconds: number;
};

type Env = Readonly<Record<string, string | undefined>>;

function requireEnv(env: Env, name: string): string {
  const value = env[name];
  if (!value) throw new Error(`${name} is not configured`);
  return value;
}

export function createAppContextFromEnv(env: Env = process.env): AppContext {
  return {
    jwksClient: new AppleJwksHttpClient(),
    allowlistSource: new EnvAllowlistSource(env),
    signingKeyProvider: new EnvSigningKeyProvider(env),
    issuer: APPLE_ISSUER,
    audience: requireEnv(env, "APPLE_AUDIENCE"),
    familyId: requireEnv(env, "FAMILY_ID"),
    tokenTtlSeconds: RELAY_TOKEN_TTL_SECONDS,
  };
}
