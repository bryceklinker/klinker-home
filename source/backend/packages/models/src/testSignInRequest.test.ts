import { describe, expect, it } from "bun:test";
import { testSignInRequestSchema } from "./testSignInRequest";

const VALID_BODY = {
  secret: "test-auth-secret",
  sub: "test-sub-1",
  email: "member@icloud.com",
};

describe("testSignInRequestSchema", () => {
  it("accepts a body with a secret, sub, and email", () => {
    const result = testSignInRequestSchema.safeParse(VALID_BODY);

    expect(result.success).toBe(true);
  });

  it("accepts a positive integer ttlSeconds", () => {
    const result = testSignInRequestSchema.safeParse({ ...VALID_BODY, ttlSeconds: 5 });

    expect(result.success).toBe(true);
  });

  it("rejects an empty secret", () => {
    const result = testSignInRequestSchema.safeParse({ ...VALID_BODY, secret: "" });

    expect(result.success).toBe(false);
  });

  it("rejects an empty sub", () => {
    const result = testSignInRequestSchema.safeParse({ ...VALID_BODY, sub: "" });

    expect(result.success).toBe(false);
  });

  it.each([
    "sub\ntest-sign-in issued sub=forged",
    "sub\rforged",
    "sub\u0000",
    "sub\u007f",
    "sub\u2028",
  ])("rejects a sub containing a control character (%j)", (sub) => {
    const result = testSignInRequestSchema.safeParse({ ...VALID_BODY, sub });

    expect(result.success).toBe(false);
  });

  it("rejects an email that is not an email address", () => {
    const result = testSignInRequestSchema.safeParse({
      ...VALID_BODY,
      email: "not-an-email",
    });

    expect(result.success).toBe(false);
  });

  it("rejects a ttlSeconds of zero", () => {
    const result = testSignInRequestSchema.safeParse({ ...VALID_BODY, ttlSeconds: 0 });

    expect(result.success).toBe(false);
  });

  it("rejects a fractional ttlSeconds", () => {
    const result = testSignInRequestSchema.safeParse({ ...VALID_BODY, ttlSeconds: 1.5 });

    expect(result.success).toBe(false);
  });
});
