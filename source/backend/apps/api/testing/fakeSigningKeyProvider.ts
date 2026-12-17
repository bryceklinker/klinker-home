import type { SigningKeyProvider } from "@family-sync/core";

export class FakeSigningKeyProvider implements SigningKeyProvider {
  constructor(private signingKey: Uint8Array) {}

  async getSigningKey(): Promise<Uint8Array> {
    return this.signingKey;
  }

  setSigningKey(signingKey: Uint8Array): void {
    this.signingKey = signingKey;
  }
}
