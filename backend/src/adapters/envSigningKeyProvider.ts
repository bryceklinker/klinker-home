import type { SigningKeyProvider } from "../ports/SigningKeyProvider";

export type SigningKeyEnv = Readonly<Record<string, string | undefined>>;

export function createEnvSigningKeyProvider(
  env: SigningKeyEnv,
): SigningKeyProvider {
  return {
    async getSigningKey(): Promise<Uint8Array> {
      const raw = env["RELAY_TOKEN_SIGNING_KEY"];
      if (!raw) throw new Error("RELAY_TOKEN_SIGNING_KEY is not configured");
      return new TextEncoder().encode(raw);
    },
  };
}
