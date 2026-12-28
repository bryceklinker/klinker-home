import * as pulumi from "@pulumi/pulumi";
import * as monitor from "@pulumi/azure-native/monitor";
import * as resources from "@pulumi/azure-native/resources";
import * as webpubsub from "@pulumi/azure-native/webpubsub";

export interface WebPubSubServiceResult {
  readonly service: webpubsub.WebPubSub;
  readonly hubName: string;
  readonly connectionString: pulumi.Output<string>;
}

export function createWebPubSubService(
  stack: string,
  resourceGroup: resources.ResourceGroup,
  location: string,
  familyId: string,
): WebPubSubServiceResult {
  const resourceName = `wps-familysync-${stack}`;
  const service = new webpubsub.WebPubSub(resourceName, {
    resourceName,
    resourceGroupName: resourceGroup.name,
    location,
    // Always-free, not time-limited (infrastructure-design.md's
    // always-free-tier table) -- F1's connection/message caps are an
    // accepted constraint at family scale, not a reason to upgrade.
    sku: { name: "Free_F1", tier: "Free", capacity: 1 },
  });

  const keys = webpubsub.listWebPubSubKeysOutput({
    resourceGroupName: resourceGroup.name,
    resourceName: service.name,
  });

  return {
    service,
    hubName: familyId,
    connectionString: keys.apply((k) => k.primaryConnectionString ?? ""),
  };
}

/**
 * Created only once the relay Container App exists: the hub's event
 * handler needs that app's FQDN, so this is a second pass over the
 * service created by createWebPubSubService, not something the service
 * resource itself can declare up front.
 */
export function createWebPubSubHub(
  service: webpubsub.WebPubSub,
  resourceGroup: resources.ResourceGroup,
  hubName: string,
  relayWebhookUrl: pulumi.Input<string>,
): webpubsub.WebPubSubHub {
  return new webpubsub.WebPubSubHub(
    `${hubName}-hub`,
    {
      hubName,
      resourceName: service.name,
      resourceGroupName: resourceGroup.name,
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

/**
 * Scoped ONLY to ConnectivityLogs + metrics, never a content-capturing
 * category (observability-design.md's "Explicit, named boundary on what
 * 'enabling diagnostics' means here") -- full_state frames can carry real
 * family content, and this is the boundary that keeps it out of Azure
 * Monitor.
 */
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
