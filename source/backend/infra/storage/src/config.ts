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
    // getSecret, not requireSecret: pulumi-pr-preview.yml's automated
    // storage-preview job (every PR touching source/backend/infra/**)
    // never sets this config -- it's a read-only diff check, not a real
    // deploy. Defaulting to "" lets that preview keep running without
    // this secret; only deploy.yml's storage-up (and storage-preview,
    // for an accurate diff) thread the real FAMILY_ALLOWED_EMAILS value
    // in via config-map.
    allowedEmails: config.getSecret("allowedEmails") ?? pulumi.output(""),
  };
}
