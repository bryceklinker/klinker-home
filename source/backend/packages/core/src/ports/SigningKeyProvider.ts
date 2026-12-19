export interface SigningKeyProvider {
  getSigningKey(): Promise<Uint8Array>;
}
