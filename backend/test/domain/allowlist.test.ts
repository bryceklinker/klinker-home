import { describe, expect, it } from "bun:test";
import { isEmailAllowed, parseAllowlist } from "../../src/domain/allowlist";

describe("parseAllowlist", () => {
  it("splits newline-separated entries", () => {
    const result = parseAllowlist("mom@icloud.com\ndad@example.com");
    expect(result).toEqual(new Set(["mom@icloud.com", "dad@example.com"]));
  });

  it("splits comma-separated entries", () => {
    const result = parseAllowlist("mom@icloud.com,dad@example.com");
    expect(result).toEqual(new Set(["mom@icloud.com", "dad@example.com"]));
  });

  it("normalizes case and trims whitespace per entry", () => {
    const result = parseAllowlist("  Mom@iCloud.com \n DAD@example.com ");
    expect(result).toEqual(new Set(["mom@icloud.com", "dad@example.com"]));
  });

  it("drops empty entries from blank lines or trailing separators", () => {
    const result = parseAllowlist("mom@icloud.com\n\n,dad@example.com,");
    expect(result).toEqual(new Set(["mom@icloud.com", "dad@example.com"]));
  });

  it("returns an empty set for an empty string", () => {
    expect(parseAllowlist("")).toEqual(new Set());
  });
});

describe("isEmailAllowed", () => {
  it("is true when the normalized email is a member", () => {
    const allowlist = new Set(["mom@icloud.com"]);
    expect(isEmailAllowed("mom@icloud.com", allowlist)).toBe(true);
  });

  it("is false when the normalized email is not a member", () => {
    const allowlist = new Set(["mom@icloud.com"]);
    expect(isEmailAllowed("stranger@example.com", allowlist)).toBe(false);
  });
});
