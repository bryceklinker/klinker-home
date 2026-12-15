import { createLocalJWKSet, jwtVerify } from "jose";
import type { JSONWebKeySet, JWTPayload } from "jose";
import { z } from "zod";

const appleIdentityClaimsSchema = z.object({
  sub: z.string().min(1),
  email: z.string().min(1),
});

export type AppleIdentityClaims = z.infer<typeof appleIdentityClaimsSchema>;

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
    return await verifyWithJwks(token, jwks, options);
  } catch {
    return null;
  }
}

async function verifyWithJwks(
  token: string,
  jwks: JSONWebKeySet,
  options: VerifyAppleIdentityTokenOptions,
): Promise<JWTPayload> {
  const keySet = createLocalJWKSet(jwks);
  const { payload } = await jwtVerify(token, keySet, {
    issuer: options.issuer,
    audience: options.audience,
    currentDate: options.now,
  });
  return payload;
}

function extractIdentityClaims(payload: JWTPayload): AppleIdentityClaims | null {
  const result = appleIdentityClaimsSchema.safeParse(payload);
  return result.success ? result.data : null;
}
