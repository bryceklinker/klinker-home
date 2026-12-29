import * as operationalinsights from "@pulumi/azure-native/operationalinsights";
import * as resources from "@pulumi/azure-native/resources";
import { ResourceNamer } from "@family-sync/infra-shared";

const ANALYTICS_RETENTION_DAYS = 30;

export interface LogAnalyticsResult {
  readonly workspace: operationalinsights.Workspace;
  readonly verboseLogsTable: operationalinsights.Table;
}

export function createLogAnalytics(
  namer: ResourceNamer,
  resourceGroup: resources.ResourceGroup,
  location: string,
): LogAnalyticsResult {
  const workspaceName = namer.name("log-analytics-workspace");
  const workspace = new operationalinsights.Workspace(workspaceName, {
    workspaceName,
    resourceGroupName: resourceGroup.name,
    location,
    sku: { name: "PerGB2018" },
    retentionInDays: ANALYTICS_RETENTION_DAYS,
  });

  // Azure Monitor's own custom-table naming convention (a `_CL` suffix),
  // not the ResourceNamer's Azure-resource convention -- and Basic-plan
  // retention is a platform-fixed, read-only value, so it isn't set here.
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

  return { workspace, verboseLogsTable };
}
