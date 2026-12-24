import { createHash, timingSafeEqual } from "node:crypto";
import { normalizeEmail } from "../domain/email";
import { issueRelayToken } from "./issue-relay-token";
import type { SignInDependencies, SignInResult } from "./sign-in";

export type TestAuthSignInDependencies = SignInDependencies & {
  testAuthSecret: string;
};

export type TestSignInInput = {
  secret: string;
  sub: string;
  email: string;
  ttlSeconds?: number;
};

export async function testSignIn(
  deps: TestAuthSignInDependencies,
  input: TestSignInInput,
): Promise<SignInResult> {
  if (!isSameSecret(input.secret, deps.testAuthSecret)) return { ok: false };

  const allowed = await deps.allowlistSource.isAllowed(normalizeEmail(input.email));
  if (!allowed) return { ok: false };

  return issueRelayToken(deps, input.sub, cappedTtlSeconds(deps, input.ttlSeconds));
}

// Why: ttlSeconds exists only to shorten expiry for tests; capping (not rejecting)
// keeps the test secret from minting a token that outlives a normal sign-in.
function cappedTtlSeconds(deps: TestAuthSignInDependencies, ttlSeconds?: number): number {
  return Math.min(ttlSeconds ?? deps.tokenTtlSeconds, deps.tokenTtlSeconds);
}

// Why: hashing first gives timingSafeEqual equal-length inputs, so neither the
// comparison time nor a length mismatch leaks anything about the secret.
function isSameSecret(candidate: string, expected: string): boolean {
  return timingSafeEqual(sha256(candidate), sha256(expected));
}

function sha256(value: string): Buffer {
  return createHash("sha256").update(value).digest();
}
