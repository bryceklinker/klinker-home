import * as pulumi from "@pulumi/pulumi";

export interface InfraSettings {
  readonly stack: string;
  readonly location: string;
  readonly appleAudience: string;
  readonly familyId: string;
  readonly imageRepository: string;
  readonly apiImageTag: string;
  readonly relayImageTag: string;
  readonly ghcrPullUsername: string;
  readonly ghcrPullToken: pulumi.Output<string>;
  readonly allowTestAuthRequested: boolean;
  readonly budgetAmountUsd: number;
  readonly budgetAlertEmails: string[];
}

export function loadInfraSettings(): InfraSettings {
  const config = new pulumi.Config();
  return {
    stack: pulumi.getStack(),
    location: config.get("location") ?? "eastus2",
    appleAudience: config.require("appleAudience"),
    familyId: config.require("familyId"),
    imageRepository: config.require("imageRepository"),
    apiImageTag: config.require("apiImageTag"),
    relayImageTag: config.require("relayImageTag"),
    ghcrPullUsername: config.require("ghcrPullUsername"),
    ghcrPullToken: config.requireSecret("ghcrPullToken"),
    allowTestAuthRequested: config.getBoolean("allowTestAuth") ?? false,
    budgetAmountUsd: config.getNumber("budgetAmountUsd") ?? 5,
    budgetAlertEmails: config.requireObject<string[]>("budgetAlertEmails"),
  };
}
