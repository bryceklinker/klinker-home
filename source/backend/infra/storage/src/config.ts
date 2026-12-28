import * as pulumi from "@pulumi/pulumi";

export interface StorageSettings {
  readonly stack: string;
  readonly location: string;
  readonly budgetAmountUsd: number;
  readonly budgetAlertEmails: string[];
}

export function loadStorageSettings(): StorageSettings {
  const config = new pulumi.Config();
  return {
    stack: pulumi.getStack(),
    location: config.get("location") ?? "eastus2",
    budgetAmountUsd: config.getNumber("budgetAmountUsd") ?? 5,
    budgetAlertEmails: config.requireObject<string[]>("budgetAlertEmails"),
  };
}
