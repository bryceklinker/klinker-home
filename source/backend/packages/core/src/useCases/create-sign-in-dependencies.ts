import { AppleJwksHttpClient } from "../adapters/apple-jwks-http-client";
import { StaticAllowlistSource } from "../adapters/static-allowlist-source";
import { StaticSigningKeyProvider } from "../adapters/static-signing-key-provider";
import type { SignInDependencies } from "./sign-in";

const APPLE_ISSUER = "https://appleid.apple.com";
const RELAY_TOKEN_TTL_SECONDS = 3600;

export type SignInConfig = {
  appleAudience: string;
  familyId: string;
  familyAllowedEmails: string;
  relayTokenSigningKey: string;
};

export function createSignInDependencies(config: SignInConfig): SignInDependencies {
  return {
    jwksClient: new AppleJwksHttpClient(),
    allowlistSource: new StaticAllowlistSource(config.familyAllowedEmails),
    signingKeyProvider: new StaticSigningKeyProvider(config.relayTokenSigningKey),
    issuer: APPLE_ISSUER,
    audience: config.appleAudience,
    familyId: config.familyId,
    tokenTtlSeconds: RELAY_TOKEN_TTL_SECONDS,
  };
}
