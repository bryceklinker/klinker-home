import { describe, expect, it } from "bun:test";
import { normalizeEmail } from "../../src/domain/email";

describe("normalizeEmail", () => {
  it("lowercases the email", () => {
    expect(normalizeEmail("Mom@iCloud.com")).toBe("mom@icloud.com");
  });

  it("trims surrounding whitespace", () => {
    expect(normalizeEmail("  dad@example.com  ")).toBe("dad@example.com");
  });

  it("is idempotent on already-normalized input", () => {
    expect(normalizeEmail("kid@privaterelay.appleid.com")).toBe(
      "kid@privaterelay.appleid.com",
    );
  });
});
