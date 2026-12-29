import * as pulumi from "@pulumi/pulumi";
import { describe, expect, it } from "bun:test";
import { promiseOf } from "@family-sync/infra-shared/testing";
import { decodeBase64AllowedEmails } from "./config";

describe("decodeBase64AllowedEmails", () => {
  it("decodes a base64-encoded multiline allowlist back to its original value", async () => {
    const original = "mom@icloud.com\ndad@example.com";
    const encoded = Buffer.from(original, "utf-8").toString("base64");

    const result = await promiseOf(
      decodeBase64AllowedEmails(pulumi.output(encoded)),
    );

    expect(result).toBe(original);
  });

  it("defaults to an empty string when no config value is set", async () => {
    const result = await promiseOf(decodeBase64AllowedEmails(undefined));

    expect(result).toBe("");
  });
});
