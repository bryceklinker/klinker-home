import { verifyAppleIdentityToken } from "../domain/apple-identity-token";
import { normalizeEmail } from "../domain/email";
import type { AllowlistSource } from "../ports/allowlist-source";
import type { AppleJwksClient } from "../ports/apple-jwks-client";
import type { SigningKeyProvider } from "../ports/signing-key-provider";
import { issueRelayToken } from "./issue-relay-token";

export type SignInDependencies = {
  jwksClient: AppleJwksClient;
  allowlistSource: AllowlistSource;
  signingKeyProvider: SigningKeyProvider;
  issuer: string;
  audience: string;
  familyId: string;
  tokenTtlSeconds: number;
  clock?: () => Date;
};

export type SignInInput = {
  identityToken: string;
};

export type SignInResult =
  { ok: true; relayToken: string; expiresAt: string } | { ok: false };

export async function signIn(
  deps: SignInDependencies,
  input: SignInInput,
): Promise<SignInResult> {
  const claims = await verifyIdentity(deps, input.identityToken);
  if (!claims) return { ok: false };

  const allowed = await deps.allowlistSource.isAllowed(normalizeEmail(claims.email));
  if (!allowed) return { ok: false };

  return issueRelayToken(deps, claims.sub, deps.tokenTtlSeconds);
}

async function verifyIdentity(deps: SignInDependencies, token: string) {
  const jwks = await deps.jwksClient.fetchJwks();
  const now = deps.clock?.() ?? new Date();
  return verifyAppleIdentityToken(token, jwks, {
    issuer: deps.issuer,
    audience: deps.audience,
    now,
  });
}
