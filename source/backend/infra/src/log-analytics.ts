import * as pulumi from "@pulumi/pulumi";
import * as operationalinsights from "@pulumi/azure-native/operationalinsights";
import * as resources from "@pulumi/azure-native/resources";

// 30 days is the practical floor for the Analytics table plan (see
// observability-design.md's "Cost and retention" -- confirm Azure's
// current minimum before changing).
const ANALYTICS_RETENTION_DAYS = 30;

export interface LogAnalyticsResult {
  readonly workspace: operationalinsights.Workspace;
  readonly verboseLogsTable: operationalinsights.Table;
  readonly customerId: pulumi.Output<string>;
  readonly sharedKey: pulumi.Output<string>;
}

export function createLogAnalytics(
  stack: string,
  resourceGroup: resources.ResourceGroup,
  location: string,
): LogAnalyticsResult {
  const workspaceName = `log-familysync-${stack}`;
  const workspace = new operationalinsights.Workspace(workspaceName, {
    workspaceName,
    resourceGroupName: resourceGroup.name,
    location,
    sku: { name: "PerGB2018" },
    retentionInDays: ANALYTICS_RETENTION_DAYS,
  });

  // A separate Basic Logs table for verbose/debug-level data, kept apart
  // from the Analytics-plan tables above so turning up log verbosity
  // during troubleshooting (observability-design.md's "Runtime levers")
  // never inflates the 30-day Analytics ingestion volume. Basic-plan
  // retention is a read-only, platform-fixed value (currently ~8 days;
  // confirm at implementation time) -- it cannot be set here.
  const verboseLogsTable = new operationalinsights.Table(
    "AppVerboseLogs_CL",
    {
      workspaceName: workspace.name,
      resourceGroupName: resourceGroup.name,
      tableName: "AppVerboseLogs_CL",
      plan: "Basic",
      schema: {
        name: "AppVerboseLogs_CL",
        columns: [
          { name: "TimeGenerated", type: "DateTime" },
          { name: "Message", type: "String" },
          { name: "SeverityLevel", type: "String" },
          { name: "Properties", type: "Dynamic" },
        ],
      },
    },
    { parent: workspace },
  );

  const sharedKeys = operationalinsights.getWorkspaceSharedKeysOutput({
    resourceGroupName: resourceGroup.name,
    workspaceName: workspace.name,
  });

  return {
    workspace,
    verboseLogsTable,
    customerId: workspace.customerId,
    sharedKey: sharedKeys.apply((keys) => keys.primarySharedKey ?? ""),
  };
}
