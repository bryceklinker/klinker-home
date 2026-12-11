import { isEmailAllowed, parseAllowlist } from "../domain/allowlist";
import { normalizeEmail } from "../domain/email";
import type { AllowlistSource } from "../ports/AllowlistSource";

export type AllowlistEnv = Readonly<Record<string, string | undefined>>;

export class EnvAllowlistSource implements AllowlistSource {
  constructor(private readonly env: AllowlistEnv) {}

  async isAllowed(email: string): Promise<boolean> {
    const allowlist = parseAllowlist(this.env["FAMILY_ALLOWED_EMAILS"] ?? "");
    return isEmailAllowed(normalizeEmail(email), allowlist);
  }
}
