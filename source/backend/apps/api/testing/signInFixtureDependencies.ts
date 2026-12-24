import {
  AppleJwksHttpClient,
  StaticAllowlistSource,
  StaticSigningKeyProvider,
} from "@family-sync/core";
import type {
  AllowlistSource,
  SignInDependencies,
  SigningKeyProvider,
} from "@family-sync/core";
import { createTestAppleKeyPair, mockHttpResponse } from "@family-sync/testing-http";

export const TEST_ISSUER = "https://appleid.apple.com";
export const TEST_AUDIENCE = "com.example.family-sync";
export const TEST_FAMILY_ID = "family-1";
export const TEST_TOKEN_TTL_SECONDS = 3600;

const APPLE_JWKS_URL = "https://appleid.apple.com/auth/keys";
const DEFAULT_ALLOWED_EMAIL = "member@icloud.com";
const DEFAULT_SIGNING_KEY = "test-relay-signing-key";

export type SignInFixtureDependencies = SignInDependencies & {
  signToken: (claims: Record<string, unknown>) => Promise<string>;
};

export type SignInFixtureDependenciesOverrides = {
  allowlistSource?: AllowlistSource;
  signingKeyProvider?: SigningKeyProvider;
};

export async function createSignInFixtureDependencies(
  overrides: SignInFixtureDependenciesOverrides = {},
): Promise<SignInFixtureDependencies> {
  const appleKeyPair = await createTestAppleKeyPair();
  mockHttpResponse(APPLE_JWKS_URL, { body: appleKeyPair.jwks });

  return {
    ...buildDefaultDependencies(overrides),
    signToken: appleKeyPair.signToken,
  };
}

function buildDefaultDependencies(
  overrides: SignInFixtureDependenciesOverrides,
): SignInDependencies {
  return {
    jwksClient: new AppleJwksHttpClient(),
    allowlistSource:
      overrides.allowlistSource ?? new StaticAllowlistSource(DEFAULT_ALLOWED_EMAIL),
    signingKeyProvider:
      overrides.signingKeyProvider ?? new StaticSigningKeyProvider(DEFAULT_SIGNING_KEY),
    issuer: TEST_ISSUER,
    audience: TEST_AUDIENCE,
    familyId: TEST_FAMILY_ID,
    tokenTtlSeconds: TEST_TOKEN_TTL_SECONDS,
  };
}
