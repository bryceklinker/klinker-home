import type { AllowlistSource } from "../src/ports/AllowlistSource";

export class FakeAllowlistSource implements AllowlistSource {
  calls: string[] = [];

  constructor(private allowedEmails: readonly string[]) {}

  async isAllowed(email: string): Promise<boolean> {
    this.calls.push(email);
    return this.allowedEmails.includes(email);
  }

  setAllowedEmails(allowedEmails: readonly string[]): void {
    this.allowedEmails = allowedEmails;
  }
}
