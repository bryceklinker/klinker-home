import { verifyAppleIdentityToken } from "../domain/apple-identity-token";
import { normalizeEmail } from "../domain/email";
import { buildRelayTokenClaims, signRelayToken } from "../domain/relay-token";
import type { AllowlistSource } from "../ports/allowlist-source";
import type { AppleJwksClient } from "../ports/apple-jwks-client";
import type { SigningKeyProvider } from "../ports/signing-key-provider";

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

  return issueRelayToken(deps, claims.sub);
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

async function issueRelayToken(
  deps: SignInDependencies,
  sub: string,
): Promise<SignInResult> {
  const now = deps.clock?.() ?? new Date();
  const relayClaims = buildRelayTokenClaims(
    sub,
    deps.familyId,
    now,
    deps.tokenTtlSeconds,
  );
  const relayToken = await signRelayTokenWithProvidedKey(deps, relayClaims);
  const expiresAt = new Date(relayClaims.exp * 1000).toISOString();
  return { ok: true, relayToken, expiresAt };
}

async function signRelayTokenWithProvidedKey(
  deps: SignInDependencies,
  relayClaims: Parameters<typeof signRelayToken>[0],
): Promise<string> {
  const signingKey = await deps.signingKeyProvider.getSigningKey();
  return signRelayToken(relayClaims, signingKey);
}
