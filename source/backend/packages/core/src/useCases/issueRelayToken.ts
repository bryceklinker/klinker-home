import { buildRelayTokenClaims, signRelayToken } from "../domain/relayToken";
import type { SignInDependencies, SignInResult } from "./signIn";

type RelayTokenIssuer = Pick<
  SignInDependencies,
  "signingKeyProvider" | "familyId" | "clock"
>;

export async function issueRelayToken(
  deps: RelayTokenIssuer,
  sub: string,
  ttlSeconds: number,
): Promise<SignInResult> {
  const now = deps.clock?.() ?? new Date();
  const relayClaims = buildRelayTokenClaims(sub, deps.familyId, now, ttlSeconds);
  const signingKey = await deps.signingKeyProvider.getSigningKey();
  const relayToken = await signRelayToken(relayClaims, signingKey);
  const expiresAt = new Date(relayClaims.exp * 1000).toISOString();
  return { ok: true, relayToken, expiresAt };
}
