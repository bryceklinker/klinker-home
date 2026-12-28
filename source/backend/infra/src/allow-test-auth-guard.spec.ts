import { describe, expect, it } from "bun:test";
import { resolveTestAuthEnv } from "./allow-test-auth-guard";

describe("resolveTestAuthEnv", () => {
  it("returns null when test auth was not requested, regardless of stack", () => {
    expect(resolveTestAuthEnv("dev", false, "a-secret")).toBeNull();
    expect(resolveTestAuthEnv("prod", false, "a-secret")).toBeNull();
  });

  it("produces the env vars when requested on the dev stack", () => {
    const result = resolveTestAuthEnv("dev", true, "a-secret");
    expect(result).toEqual({
      ALLOW_TEST_AUTH: "true",
      TEST_AUTH_SECRET: "a-secret",
    });
  });

  it("refuses when requested on the prod stack", () => {
    expect(() => resolveTestAuthEnv("prod", true, "a-secret")).toThrow(
      /dev/i,
    );
  });

  it("refuses when requested on any stack name other than the literal 'dev'", () => {
    expect(() => resolveTestAuthEnv("staging", true, "a-secret")).toThrow();
    expect(() => resolveTestAuthEnv("Dev", true, "a-secret")).toThrow();
    expect(() => resolveTestAuthEnv("development", true, "a-secret")).toThrow();
  });

  it("refuses on the dev stack if no secret is available to hand out", () => {
    expect(() => resolveTestAuthEnv("dev", true, "")).toThrow();
    expect(() => resolveTestAuthEnv("dev", true, undefined)).toThrow();
  });
});
