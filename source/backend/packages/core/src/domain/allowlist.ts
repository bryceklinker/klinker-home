import { normalizeEmail } from "./email";

export function parseAllowlist(raw: string): ReadonlySet<string> {
  const entries = raw
    .split(/[\n,]+/)
    .map((entry) => normalizeEmail(entry))
    .filter((entry) => entry.length > 0);
  return new Set(entries);
}

export function isEmailAllowed(
  normalizedEmail: string,
  allowlist: ReadonlySet<string>,
): boolean {
  return allowlist.has(normalizedEmail);
}
