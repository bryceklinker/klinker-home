import { AppleJwksHttpClient } from "./adapters/appleJwksHttpClient";
import { StaticAllowlistSource } from "./adapters/staticAllowlistSource";
import { StaticSigningKeyProvider } from "./adapters/staticSigningKeyProvider";
import type { AppSettings } from "./config";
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

export function createAppContext(settings: AppSettings): AppContext {
  return {
    jwksClient: new AppleJwksHttpClient(),
    allowlistSource: new StaticAllowlistSource(settings.FAMILY_ALLOWED_EMAILS),
    signingKeyProvider: new StaticSigningKeyProvider(settings.RELAY_TOKEN_SIGNING_KEY),
    issuer: APPLE_ISSUER,
    audience: settings.APPLE_AUDIENCE,
    familyId: settings.FAMILY_ID,
    tokenTtlSeconds: RELAY_TOKEN_TTL_SECONDS,
  };
}
