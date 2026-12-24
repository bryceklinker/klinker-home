import { describe, expect, it } from "bun:test";
import { SignInRequestSchema } from "./sign-in-request";

describe("SignInRequestSchema", () => {
  it("accepts a body with a non-empty identityToken", () => {
    const result = SignInRequestSchema.safeParse({ identityToken: "a-real-token" });

    expect(result.success).toBe(true);
  });

  it("rejects a body missing identityToken", () => {
    const result = SignInRequestSchema.safeParse({});

    expect(result.success).toBe(false);
  });

  it("rejects a non-string identityToken", () => {
    const result = SignInRequestSchema.safeParse({ identityToken: 12345 });

    expect(result.success).toBe(false);
  });

  it("rejects a null body", () => {
    const result = SignInRequestSchema.safeParse(null);

    expect(result.success).toBe(false);
  });
});
