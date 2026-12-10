import { createApp } from "./app";
import { createServer } from "./server";
import { createAppleJwksHttpClient } from "./adapters/appleJwksHttpClient";
import { createEnvAllowlistSource } from "./adapters/envAllowlistSource";
import { createEnvSigningKeyProvider } from "./adapters/envSigningKeyProvider";
import { createSigninHandler } from "./adapters/signinRoute";

const APPLE_ISSUER = "https://appleid.apple.com";
const RELAY_TOKEN_TTL_SECONDS = 3600;

function requireEnv(name: string): string {
  const value = process.env[name];
  if (!value) throw new Error(`${name} is not configured`);
  return value;
}

const signinHandler = createSigninHandler({
  jwksClient: createAppleJwksHttpClient(),
  allowlistSource: createEnvAllowlistSource(process.env),
  signingKeyProvider: createEnvSigningKeyProvider(process.env),
  issuer: APPLE_ISSUER,
  audience: requireEnv("APPLE_AUDIENCE"),
  familyId: requireEnv("FAMILY_ID"),
  tokenTtlSeconds: RELAY_TOKEN_TTL_SECONDS,
});

const app = createApp({ signinHandler });

if (import.meta.main) {
  const port = Number(process.env["PORT"] ?? 3000);
  const server = createServer(app, { port });
  console.log(`auth-api listening on :${server.port}`);
}

export { app };
