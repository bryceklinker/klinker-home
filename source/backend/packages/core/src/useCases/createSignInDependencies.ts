import { AppleJwksHttpClient } from "../adapters/appleJwksHttpClient";
import { StaticAllowlistSource } from "../adapters/staticAllowlistSource";
import { StaticSigningKeyProvider } from "../adapters/staticSigningKeyProvider";
import type { SignInDependencies } from "./signIn";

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
