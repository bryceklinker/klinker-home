import { describe, expect, it } from "bun:test";
import { signInRequestSchema } from "./signInRequest";

describe("signInRequestSchema", () => {
  it("accepts a body with a non-empty identityToken", () => {
    const result = signInRequestSchema.safeParse({ identityToken: "a-real-token" });

    expect(result.success).toBe(true);
  });

  it("rejects a body missing identityToken", () => {
    const result = signInRequestSchema.safeParse({});

    expect(result.success).toBe(false);
  });

  it("rejects a non-string identityToken", () => {
    const result = signInRequestSchema.safeParse({ identityToken: 12345 });

    expect(result.success).toBe(false);
  });

  it("rejects a null body", () => {
    const result = signInRequestSchema.safeParse(null);

    expect(result.success).toBe(false);
  });
});
