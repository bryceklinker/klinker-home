import { SignJWT, exportJWK, generateKeyPair } from "jose";
import type { JSONWebKeySet, KeyLike } from "jose";
import type { AppleJwksClient } from "../src/ports/AppleJwksClient";

const KEY_ID = "test-key-1";

export class FakeAppleJwksClient implements AppleJwksClient {
  private jwks: JSONWebKeySet | null = null;
  private privateKey: KeyLike | null = null;

  async fetchJwks(): Promise<JSONWebKeySet> {
    await this.ensureKeyPair();
    return this.jwks as JSONWebKeySet;
  }

  async signToken(claims: Record<string, unknown>): Promise<string> {
    await this.ensureKeyPair();
    return new SignJWT(claims)
      .setProtectedHeader({ alg: "RS256", kid: KEY_ID })
      .sign(this.privateKey as KeyLike);
  }

  private async ensureKeyPair(): Promise<void> {
    if (this.jwks && this.privateKey) return;
    const keyPair = await generateKeyPair("RS256");
    this.privateKey = keyPair.privateKey;
    const publicJwk = await exportJWK(keyPair.publicKey);
    this.jwks = { keys: [{ ...publicJwk, kid: KEY_ID, alg: "RS256", use: "sig" }] };
  }
}
