import { SignJWT, jwtVerify } from "jose";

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

export async function verifyRelayToken(
  token: string,
  signingKey: Uint8Array,
  now: Date,
): Promise<RelayTokenClaims | null> {
  try {
    const { payload } = await jwtVerify(token, signingKey, {
      algorithms: ["HS256"],
      currentDate: now,
    });
    return parseRelayTokenClaims(payload);
  } catch {
    return null;
  }
}

function parseRelayTokenClaims(
  payload: Record<string, unknown>,
): RelayTokenClaims | null {
  const { sub, familyId, exp } = payload;
  if (
    typeof sub !== "string" ||
    typeof familyId !== "string" ||
    typeof exp !== "number"
  ) {
    return null;
  }
  return { sub, familyId, exp };
}
