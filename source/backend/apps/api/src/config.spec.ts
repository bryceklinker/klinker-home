import { describe, expect, it } from "bun:test";
import { loadAppSettings } from "./config";

const VALID_ENV = {
  APPLE_AUDIENCE: "com.example.family-sync",
  FAMILY_ID: "family-1",
  RELAY_TOKEN_SIGNING_KEY: "relay-signing-key-material",
};

describe("loadAppSettings", () => {
  it("parses a fully-configured env into validated settings", () => {
    const settings = loadAppSettings(VALID_ENV);

    expect(settings).toEqual({
      APPLE_AUDIENCE: "com.example.family-sync",
      FAMILY_ID: "family-1",
      FAMILY_ALLOWED_EMAILS: "",
      RELAY_TOKEN_SIGNING_KEY: "relay-signing-key-material",
      PORT: 3000,
      HOST: "0.0.0.0",
      ALLOW_TEST_AUTH: false,
      TEST_AUTH_SECRET: "",
    });
  });

  it('enables test auth with its secret when ALLOW_TEST_AUTH is "true"', () => {
    const settings = loadAppSettings({
      ...VALID_ENV,
      ALLOW_TEST_AUTH: "true",
      TEST_AUTH_SECRET: "test-auth-secret",
    });

    expect(settings.ALLOW_TEST_AUTH).toBe(true);
    expect(settings.TEST_AUTH_SECRET).toBe("test-auth-secret");
  });

  it('leaves test auth disabled when ALLOW_TEST_AUTH is anything other than "true"', () => {
    const settings = loadAppSettings({
      ...VALID_ENV,
      ALLOW_TEST_AUTH: "yes",
      TEST_AUTH_SECRET: "test-auth-secret",
    });

    expect(settings.ALLOW_TEST_AUTH).toBe(false);
  });

  it('throws a clear error when ALLOW_TEST_AUTH is "true" and TEST_AUTH_SECRET is unset', () => {
    expect(() => loadAppSettings({ ...VALID_ENV, ALLOW_TEST_AUTH: "true" })).toThrow(
      "TEST_AUTH_SECRET is not configured (required when ALLOW_TEST_AUTH=true)",
    );
  });

  it('throws a clear error when ALLOW_TEST_AUTH is "true" and TEST_AUTH_SECRET is empty', () => {
    expect(() =>
      loadAppSettings({ ...VALID_ENV, ALLOW_TEST_AUTH: "true", TEST_AUTH_SECRET: "" }),
    ).toThrow("TEST_AUTH_SECRET is not configured (required when ALLOW_TEST_AUTH=true)");
  });

  it("carries through FAMILY_ALLOWED_EMAILS when configured", () => {
    const settings = loadAppSettings({
      ...VALID_ENV,
      FAMILY_ALLOWED_EMAILS: "mom@icloud.com\ndad@example.com",
    });

    expect(settings.FAMILY_ALLOWED_EMAILS).toBe("mom@icloud.com\ndad@example.com");
  });

  it("defaults FAMILY_ALLOWED_EMAILS to an empty string when unset (reject-all, not a startup failure)", () => {
    const settings = loadAppSettings(VALID_ENV);

    expect(settings.FAMILY_ALLOWED_EMAILS).toBe("");
  });

  it("coerces a numeric PORT string from the environment", () => {
    const settings = loadAppSettings({ ...VALID_ENV, PORT: "4100" });

    expect(settings.PORT).toBe(4100);
  });

  it("defaults PORT to 3000 when unset", () => {
    const settings = loadAppSettings(VALID_ENV);

    expect(settings.PORT).toBe(3000);
  });

  it("throws a clear error when PORT is not a positive integer", () => {
    expect(() => loadAppSettings({ ...VALID_ENV, PORT: "not-a-number" })).toThrow(
      "PORT must be a positive integer",
    );
  });

  it("throws a clear error when PORT is zero", () => {
    expect(() => loadAppSettings({ ...VALID_ENV, PORT: "0" })).toThrow(
      "PORT must be a positive integer",
    );
  });

  it("carries through HOST when configured", () => {
    const settings = loadAppSettings({ ...VALID_ENV, HOST: "127.0.0.1" });

    expect(settings.HOST).toBe("127.0.0.1");
  });

  it("defaults HOST to 0.0.0.0 when unset", () => {
    const settings = loadAppSettings(VALID_ENV);

    expect(settings.HOST).toBe("0.0.0.0");
  });

  it("throws a clear error when HOST is an empty string", () => {
    expect(() => loadAppSettings({ ...VALID_ENV, HOST: "" })).toThrow(
      "HOST must not be empty",
    );
  });

  it("throws a clear error when APPLE_AUDIENCE is unset", () => {
    expect(() => loadAppSettings({ ...VALID_ENV, APPLE_AUDIENCE: undefined })).toThrow(
      "APPLE_AUDIENCE is not configured",
    );
  });

  it("throws a clear error when APPLE_AUDIENCE is an empty string", () => {
    expect(() => loadAppSettings({ ...VALID_ENV, APPLE_AUDIENCE: "" })).toThrow(
      "APPLE_AUDIENCE is not configured",
    );
  });

  it("throws a clear error when FAMILY_ID is unset", () => {
    expect(() => loadAppSettings({ ...VALID_ENV, FAMILY_ID: undefined })).toThrow(
      "FAMILY_ID is not configured",
    );
  });

  it("throws a clear error when RELAY_TOKEN_SIGNING_KEY is unset", () => {
    expect(() =>
      loadAppSettings({ ...VALID_ENV, RELAY_TOKEN_SIGNING_KEY: undefined }),
    ).toThrow("RELAY_TOKEN_SIGNING_KEY is not configured");
  });

  it("reports every missing required field in a single error, not just the first", () => {
    expect(() => loadAppSettings({})).toThrow(
      "APPLE_AUDIENCE is not configured; FAMILY_ID is not configured; RELAY_TOKEN_SIGNING_KEY is not configured",
    );
  });
});
