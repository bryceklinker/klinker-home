import * as pulumi from "@pulumi/pulumi";

export interface ComputeSettings {
  readonly stack: string;
  readonly appleAudience: string;
  readonly familyId: string;
  readonly imageRepository: string;
  readonly apiImageTag: string;
  readonly relayImageTag: string;
  readonly ghcrPullUsername: string;
  readonly ghcrPullToken: pulumi.Output<string>;
  readonly allowTestAuthRequested: boolean;
}

export function loadComputeSettings(): ComputeSettings {
  const config = new pulumi.Config();
  return {
    stack: pulumi.getStack(),
    appleAudience: config.require("appleAudience"),
    familyId: config.require("familyId"),
    imageRepository: config.require("imageRepository"),
    apiImageTag: config.require("apiImageTag"),
    relayImageTag: config.require("relayImageTag"),
    ghcrPullUsername: config.require("ghcrPullUsername"),
    ghcrPullToken: config.requireSecret("ghcrPullToken"),
    allowTestAuthRequested: config.getBoolean("allowTestAuth") ?? false,
  };
}
