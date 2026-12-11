import type { AppContext } from "../src/context";
import { FakeAllowlistSource } from "./fakeAllowlistSource";
import { FakeAppleJwksClient } from "./fakeAppleJwksClient";
import { FakeSigningKeyProvider } from "./fakeSigningKeyProvider";

export const TEST_ISSUER = "https://appleid.apple.com";
export const TEST_AUDIENCE = "com.example.family-sync";
export const TEST_FAMILY_ID = "family-1";
export const TEST_TOKEN_TTL_SECONDS = 3600;

const DEFAULT_ALLOWED_EMAILS = ["member@icloud.com"];
const DEFAULT_SIGNING_KEY = new TextEncoder().encode("test-relay-signing-key");

export type TestAppContext = AppContext & {
  allowlistSource: FakeAllowlistSource;
  signingKeyProvider: FakeSigningKeyProvider;
  jwksClient: FakeAppleJwksClient;
};

export type TestAppContextOverrides = {
  allowlistSource?: FakeAllowlistSource;
  signingKeyProvider?: FakeSigningKeyProvider;
  jwksClient?: FakeAppleJwksClient;
};

export function createTestAppContext(
  overrides: TestAppContextOverrides = {},
): TestAppContext {
  return {
    jwksClient: overrides.jwksClient ?? new FakeAppleJwksClient(),
    allowlistSource:
      overrides.allowlistSource ?? new FakeAllowlistSource(DEFAULT_ALLOWED_EMAILS),
    signingKeyProvider:
      overrides.signingKeyProvider ?? new FakeSigningKeyProvider(DEFAULT_SIGNING_KEY),
    issuer: TEST_ISSUER,
    audience: TEST_AUDIENCE,
    familyId: TEST_FAMILY_ID,
    tokenTtlSeconds: TEST_TOKEN_TTL_SECONDS,
  };
}
