import type { SigningKeyProvider } from "../ports/signing-key-provider";

export class StaticSigningKeyProvider implements SigningKeyProvider {
  private readonly signingKey: Uint8Array;

  constructor(rawSigningKey: string) {
    this.signingKey = new TextEncoder().encode(rawSigningKey);
  }

  async getSigningKey(): Promise<Uint8Array> {
    return this.signingKey;
  }
}
