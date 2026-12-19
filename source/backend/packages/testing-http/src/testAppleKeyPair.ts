import { SignJWT, exportJWK, generateKeyPair } from "jose";
import type { JSONWebKeySet, KeyLike } from "jose";

const DEFAULT_KEY_ID = "test-key-1";

export type TestAppleKeyPair = {
  jwks: JSONWebKeySet;
  signToken: (claims: Record<string, unknown>) => Promise<string>;
};

/**
 * A pure test fixture -- an RSA key pair, its public JWKS form, and a way
 * to sign a JWT with the matching private key. Deliberately NOT a port
 * implementation: it has no `fetchJwks` method and never pretends to
 * implement AppleJwksClient. Pair it with mockHttpResponse to serve its
 * `jwks` from Apple's real JWKS URL against the real AppleJwksHttpClient.
 */
export async function createTestAppleKeyPair(
  keyId: string = DEFAULT_KEY_ID,
): Promise<TestAppleKeyPair> {
  const keyPair = await generateKeyPair("RS256");
  const publicJwk = await exportJWK(keyPair.publicKey);
  const jwks: JSONWebKeySet = {
    keys: [{ ...publicJwk, kid: keyId, alg: "RS256", use: "sig" }],
  };

  return {
    jwks,
    signToken: (claims) => signToken(claims, keyPair.privateKey, keyId),
  };
}

function signToken(
  claims: Record<string, unknown>,
  privateKey: KeyLike,
  keyId: string,
): Promise<string> {
  return new SignJWT(claims)
    .setProtectedHeader({ alg: "RS256", kid: keyId })
    .sign(privateKey);
}
