import * as pulumi from "@pulumi/pulumi";

export interface RecordedResource {
  readonly type: string;
  readonly name: string;
  readonly inputs: Record<string, unknown>;
}

export function promiseOf<T>(output: pulumi.Output<T>): Promise<T> {
  return new Promise((resolve) => {
    output.apply(resolve);
  });
}

function mockStateFor(args: pulumi.runtime.MockResourceArgs): Record<string, unknown> {
  switch (args.type) {
    case "azure-native:app:ContainerApp":
      return {
        ...args.inputs,
        identity: args.inputs.identity && {
          ...args.inputs.identity,
          principalId: `${args.name}-principal-id`,
          tenantId: "mock-tenant-id",
        },
        latestRevisionFqdn: `${args.name}.mock.azurecontainerapps.io`,
      };
    case "azure-native:keyvault:Vault":
      return {
        ...args.inputs,
        properties: {
          ...args.inputs.properties,
          vaultUri: `https://${args.name}.vault.azure.net/`,
        },
      };
    case "azure-native:operationalinsights:Workspace":
      return { ...args.inputs, customerId: "mock-customer-id" };
    case "azure-native:webpubsub:WebPubSub":
      return { ...args.inputs, hostName: `${args.name}.webpubsub.azure.com` };
    default:
      return { ...args.inputs };
  }
}

function mockCallResultFor(args: pulumi.runtime.MockCallArgs): Record<string, unknown> {
  switch (args.token) {
    case "azure-native:authorization:getClientConfig":
      return {
        clientId: "mock-client-id",
        objectId: "mock-object-id",
        subscriptionId: "mock-subscription-id",
        tenantId: "mock-tenant-id",
      };
    case "azure-native:webpubsub:listWebPubSubKeys":
      return {
        primaryConnectionString:
          "Endpoint=https://mock.webpubsub.azure.com;AccessKey=mock;",
      };
    case "azure-native:operationalinsights:getWorkspaceSharedKeys":
      return { primarySharedKey: "mock-shared-key" };
    case "azure-native:keyvault:getVault":
      return {
        id: `/subscriptions/mock-subscription-id/resourceGroups/mock-rg/providers/Microsoft.KeyVault/vaults/${args.inputs.vaultName}`,
        properties: { vaultUri: `https://${args.inputs.vaultName}.vault.azure.net/` },
      };
    case "azure-native:operationalinsights:getWorkspace":
      return {
        id: `/subscriptions/mock-subscription-id/resourceGroups/mock-rg/providers/Microsoft.OperationalInsights/workspaces/${args.inputs.workspaceName}`,
        customerId: "mock-customer-id",
      };
    default:
      return {};
  }
}

export async function setupPulumiMocks(
  stack: string,
  config: Record<string, string> = {},
  project = "family-sync-infra",
): Promise<RecordedResource[]> {
  const recorded: RecordedResource[] = [];
  pulumi.runtime.setAllConfig(config);
  await pulumi.runtime.setMocks(
    {
      newResource(args) {
        recorded.push({ type: args.type, name: args.name, inputs: args.inputs });
        return { id: `${args.name}-id`, state: mockStateFor(args) };
      },
      call(args) {
        return mockCallResultFor(args);
      },
    },
    project,
    stack,
    false,
  );
  return recorded;
}
