import * as pulumi from "@pulumi/pulumi";

export interface StorageSettings {
  readonly stack: string;
  readonly location: string;
  readonly budgetAmountUsd: number;
  readonly budgetAlertEmails: string[];
  readonly allowedEmails: pulumi.Output<string>;
}

export function loadStorageSettings(): StorageSettings {
  const config = new pulumi.Config();
  return {
    stack: pulumi.getStack(),
    location: config.get("location") ?? "eastus2",
    budgetAmountUsd: config.getNumber("budgetAmountUsd") ?? 5,
    budgetAlertEmails: config.requireObject<string[]>("budgetAlertEmails"),
    // Read from allowedEmailsBase64, not a plain allowedEmails config --
    // deploy.yml's config-map is itself a YAML document, and interpolating
    // a raw multiline secret (FAMILY_ALLOWED_EMAILS is newline-separated,
    // auth-design.md) into that YAML's block scalar corrupts its
    // indentation. deploy.yml base64-encodes the secret before passing
    // it through config-map; decodeBase64AllowedEmails reverses that here,
    // so every other consumer of `allowedEmails` sees the plain value.
    //
    // getSecret, not requireSecret: pulumi-pr-preview.yml's automated
    // storage-preview job (every PR touching source/backend/infra/**)
    // never sets this config -- it's a read-only diff check, not a real
    // deploy. Defaulting to "" lets that preview keep running without
    // this secret; only deploy.yml's storage-up (and storage-preview,
    // for an accurate diff) thread the real FAMILY_ALLOWED_EMAILS value
    // in via config-map.
    allowedEmails: decodeBase64AllowedEmails(config.getSecret("allowedEmailsBase64")),
  };
}

export function decodeBase64AllowedEmails(
  base64Value: pulumi.Output<string> | undefined,
): pulumi.Output<string> {
  return (base64Value ?? pulumi.output("")).apply((value) =>
    value ? Buffer.from(value, "base64").toString("utf-8") : "",
  );
}
