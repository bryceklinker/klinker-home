import * as pulumi from "@pulumi/pulumi";
import * as app from "@pulumi/azure-native/app";
import { ResourceNamer } from "@family-sync/infra-shared";
import type { LogAnalyticsLookup } from "./storage-lookup";

export function createManagedEnvironment(
  namer: ResourceNamer,
  resourceGroupName: string,
  location: pulumi.Input<string>,
  logAnalytics: LogAnalyticsLookup,
): app.ManagedEnvironment {
  const name = namer.name("container-apps-environment");
  return new app.ManagedEnvironment(name, {
    environmentName: name,
    resourceGroupName,
    location,
    appLogsConfiguration: {
      destination: "log-analytics",
      logAnalyticsConfiguration: {
        customerId: logAnalytics.customerId,
        sharedKey: logAnalytics.sharedKey,
      },
    },
  });
}
