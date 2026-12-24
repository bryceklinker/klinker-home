import { describe, expect, it } from "bun:test";
import { StaticSigningKeyProvider } from "./staticSigningKeyProvider";

describe("StaticSigningKeyProvider", () => {
  it("returns the configured key material as bytes", async () => {
    const provider = new StaticSigningKeyProvider("super-secret-key-material");

    const key = await provider.getSigningKey();

    expect(new TextDecoder().decode(key)).toBe("super-secret-key-material");
  });
});
