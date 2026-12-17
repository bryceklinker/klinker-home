import { describe, expect, it } from "bun:test";
import { signInResponseSchema } from "./signInResponse";

describe("signInResponseSchema", () => {
  it("accepts a relayToken and expiresAt", () => {
    const result = signInResponseSchema.safeParse({
      relayToken: "a-relay-token",
      expiresAt: "2026-01-01T01:00:00.000Z",
    });

    expect(result.success).toBe(true);
  });

  it("rejects a body missing relayToken", () => {
    const result = signInResponseSchema.safeParse({
      expiresAt: "2026-01-01T01:00:00.000Z",
    });

    expect(result.success).toBe(false);
  });

  it("rejects a body missing expiresAt", () => {
    const result = signInResponseSchema.safeParse({ relayToken: "a-relay-token" });

    expect(result.success).toBe(false);
  });
});
