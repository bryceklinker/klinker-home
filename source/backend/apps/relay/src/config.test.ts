import { describe, expect, it } from "bun:test";
import { loadAppSettings } from "./config";

const VALID_ENV = {
  FAMILY_ID: "family-1",
  RELAY_TOKEN_SIGNING_KEY: "relay-signing-key-material",
  WEBPUBSUB_CONNECTION_STRING:
    "Endpoint=https://test.webpubsub.azure.com;AccessKey=test-access-key;",
  WEBPUBSUB_HUB_NAME: "sync",
};

describe("loadAppSettings", () => {
  it("loads valid settings from the environment, defaulting PORT", () => {
    const settings = loadAppSettings(VALID_ENV);

    expect(settings).toEqual({ ...VALID_ENV, PORT: 3000 });
  });

  it("coerces a provided PORT to a number", () => {
    const settings = loadAppSettings({ ...VALID_ENV, PORT: "4000" });

    expect(settings.PORT).toBe(4000);
  });

  it("throws when FAMILY_ID is missing", () => {
    expect(() => loadAppSettings({ ...VALID_ENV, FAMILY_ID: undefined })).toThrow(
      "FAMILY_ID is not configured",
    );
  });

  it("throws when RELAY_TOKEN_SIGNING_KEY is missing", () => {
    expect(() =>
      loadAppSettings({ ...VALID_ENV, RELAY_TOKEN_SIGNING_KEY: undefined }),
    ).toThrow("RELAY_TOKEN_SIGNING_KEY is not configured");
  });

  it("throws when WEBPUBSUB_CONNECTION_STRING is missing", () => {
    expect(() =>
      loadAppSettings({ ...VALID_ENV, WEBPUBSUB_CONNECTION_STRING: undefined }),
    ).toThrow("WEBPUBSUB_CONNECTION_STRING is not configured");
  });

  it("throws when WEBPUBSUB_HUB_NAME is missing", () => {
    expect(() =>
      loadAppSettings({ ...VALID_ENV, WEBPUBSUB_HUB_NAME: undefined }),
    ).toThrow("WEBPUBSUB_HUB_NAME is not configured");
  });
});
