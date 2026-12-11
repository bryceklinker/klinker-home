import { SignJWT } from "jose";

export type RelayTokenClaims = {
  sub: string;
  familyId: string;
  exp: number;
};

export function buildRelayTokenClaims(
  sub: string,
  familyId: string,
  now: Date,
  ttlSeconds: number,
): RelayTokenClaims {
  return {
    sub,
    familyId,
    exp: Math.floor(now.getTime() / 1000) + ttlSeconds,
  };
}

export async function signRelayToken(
  claims: RelayTokenClaims,
  signingKey: Uint8Array,
): Promise<string> {
  return new SignJWT({ sub: claims.sub, familyId: claims.familyId, exp: claims.exp })
    .setProtectedHeader({ alg: "HS256" })
    .sign(signingKey);
}
