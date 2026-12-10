import { createLocalJWKSet, jwtVerify } from "jose";
import type { JSONWebKeySet, JWTPayload } from "jose";

export type AppleIdentityClaims = {
  sub: string;
  email: string;
};

export type VerifyAppleIdentityTokenOptions = {
  issuer: string;
  audience: string;
  now?: Date;
};

export async function verifyAppleIdentityToken(
  token: string,
  jwks: JSONWebKeySet,
  options: VerifyAppleIdentityTokenOptions,
): Promise<AppleIdentityClaims | null> {
  const payload = await verifySignatureAndStandardClaims(token, jwks, options);
  if (!payload) return null;
  return extractIdentityClaims(payload);
}

async function verifySignatureAndStandardClaims(
  token: string,
  jwks: JSONWebKeySet,
  options: VerifyAppleIdentityTokenOptions,
): Promise<JWTPayload | null> {
  try {
    const keySet = createLocalJWKSet(jwks);
    const { payload } = await jwtVerify(token, keySet, {
      issuer: options.issuer,
      audience: options.audience,
      currentDate: options.now,
    });
    return payload;
  } catch {
    return null;
  }
}

function extractIdentityClaims(payload: JWTPayload): AppleIdentityClaims | null {
  const { sub, email } = payload;
  if (typeof sub !== "string" || typeof email !== "string") return null;
  return { sub, email };
}
