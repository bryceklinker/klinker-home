import { isEmailAllowed, parseAllowlist } from "../domain/allowlist";
import { normalizeEmail } from "../domain/email";
import type { AllowlistSource } from "../ports/allowlist-source";

export class StaticAllowlistSource implements AllowlistSource {
  private readonly allowlist: ReadonlySet<string>;

  constructor(rawAllowedEmails: string) {
    this.allowlist = parseAllowlist(rawAllowedEmails);
  }

  async isAllowed(email: string): Promise<boolean> {
    return isEmailAllowed(normalizeEmail(email), this.allowlist);
  }
}
