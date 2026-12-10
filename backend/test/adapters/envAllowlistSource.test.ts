import { describe, expect, it } from "bun:test";
import { createEnvAllowlistSource } from "../../src/adapters/envAllowlistSource";

describe("createEnvAllowlistSource", () => {
  it("allows an email present (case-insensitively) in FAMILY_ALLOWED_EMAILS", async () => {
    const source = createEnvAllowlistSource({
      FAMILY_ALLOWED_EMAILS: "mom@icloud.com\ndad@example.com",
    });

    expect(await source.isAllowed("Mom@iCloud.com")).toBe(true);
  });

  it("rejects an email absent from the list", async () => {
    const source = createEnvAllowlistSource({
      FAMILY_ALLOWED_EMAILS: "mom@icloud.com",
    });

    expect(await source.isAllowed("stranger@example.com")).toBe(false);
  });

  it("rejects everything when the env var is unset", async () => {
    const source = createEnvAllowlistSource({});

    expect(await source.isAllowed("mom@icloud.com")).toBe(false);
  });
});
