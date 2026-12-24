import { describe, expect, it } from "bun:test";
import { StaticAllowlistSource } from "./static-allowlist-source";

describe("StaticAllowlistSource", () => {
  it("allows an email present (case-insensitively) in the configured list", async () => {
    const source = new StaticAllowlistSource("mom@icloud.com\ndad@example.com");

    expect(await source.isAllowed("Mom@iCloud.com")).toBe(true);
  });

  it("rejects an email absent from the list", async () => {
    const source = new StaticAllowlistSource("mom@icloud.com");

    expect(await source.isAllowed("stranger@example.com")).toBe(false);
  });

  it("rejects everything when configured with an empty string", async () => {
    const source = new StaticAllowlistSource("");

    expect(await source.isAllowed("mom@icloud.com")).toBe(false);
  });
});
