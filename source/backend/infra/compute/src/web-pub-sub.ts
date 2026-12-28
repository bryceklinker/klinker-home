import * as pulumi from "@pulumi/pulumi";
import * as monitor from "@pulumi/azure-native/monitor";
import * as webpubsub from "@pulumi/azure-native/webpubsub";
import { ResourceNamer } from "@family-sync/infra-shared";

export interface WebPubSubServiceResult {
  readonly service: webpubsub.WebPubSub;
  readonly hubName: string;
  readonly connectionString: pulumi.Output<string>;
}

export function createWebPubSubService(
  namer: ResourceNamer,
  resourceGroupName: string,
  location: pulumi.Input<string>,
  familyId: string,
): WebPubSubServiceResult {
  const resourceName = namer.name("web-pubsub");
  const service = new webpubsub.WebPubSub(resourceName, {
    resourceName,
    resourceGroupName,
    location,
    sku: { name: "Free_F1", tier: "Free", capacity: 1 },
  });

  const keys = webpubsub.listWebPubSubKeysOutput({
    resourceGroupName,
    resourceName: service.name,
  });

  return {
    service,
    hubName: familyId,
    connectionString: keys.apply((k) => k.primaryConnectionString ?? ""),
  };
}

export function createWebPubSubHub(
  service: webpubsub.WebPubSub,
  resourceGroupName: string,
  hubName: string,
  relayWebhookUrl: pulumi.Input<string>,
): webpubsub.WebPubSubHub {
  return new webpubsub.WebPubSubHub(
    `${hubName}-hub`,
    {
      hubName,
      resourceName: service.name,
      resourceGroupName,
      properties: {
        anonymousConnectPolicy: "allow",
        eventHandlers: [
          {
            urlTemplate: relayWebhookUrl,
            userEventPattern: "*",
            systemEvents: ["connect", "connected", "disconnected"],
          },
        ],
      },
    },
    { parent: service },
  );
}

// Scoped to ConnectivityLogs + metrics only -- never a content-capturing
// category (full_state frames can carry real family content).
export function createWebPubSubDiagnostics(
  service: webpubsub.WebPubSub,
  logAnalyticsWorkspaceId: pulumi.Input<string>,
): monitor.DiagnosticSetting {
  return new monitor.DiagnosticSetting(
    "wps-diagnostics",
    {
      resourceUri: service.id,
      workspaceId: logAnalyticsWorkspaceId,
      logs: [{ category: "ConnectivityLogs", enabled: true }],
      metrics: [{ category: "AllMetrics", enabled: true }],
    },
    { parent: service },
  );
}
