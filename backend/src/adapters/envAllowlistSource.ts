import { isEmailAllowed, parseAllowlist } from "../domain/allowlist";
import { normalizeEmail } from "../domain/email";
import type { AllowlistSource } from "../ports/AllowlistSource";

export type AllowlistEnv = Readonly<Record<string, string | undefined>>;

export function createEnvAllowlistSource(env: AllowlistEnv): AllowlistSource {
  return {
    async isAllowed(email: string): Promise<boolean> {
      const allowlist = parseAllowlist(env["FAMILY_ALLOWED_EMAILS"] ?? "");
      return isEmailAllowed(normalizeEmail(email), allowlist);
    },
  };
}
