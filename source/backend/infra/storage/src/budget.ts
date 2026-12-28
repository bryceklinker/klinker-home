import * as pulumi from "@pulumi/pulumi";
import * as consumption from "@pulumi/azure-native/consumption";
import * as resources from "@pulumi/azure-native/resources";
import { ResourceNamer } from "@family-sync/infra-shared";

export interface BudgetAlertArgs {
  readonly namer: ResourceNamer;
  readonly resourceGroup: resources.ResourceGroup;
  readonly subscriptionId: pulumi.Input<string>;
  readonly amountUsd: number;
  readonly alertEmails: string[];
}

function startOfThisMonthIso(): string {
  const date = new Date();
  date.setUTCDate(1);
  date.setUTCHours(0, 0, 0, 0);
  return date.toISOString();
}

export function createBudgetAlert(args: BudgetAlertArgs): consumption.Budget {
  const { namer, resourceGroup, subscriptionId, amountUsd, alertEmails } = args;
  const name = namer.name("budget");
  const scope = pulumi.interpolate`/subscriptions/${subscriptionId}/resourceGroups/${resourceGroup.name}`;

  return new consumption.Budget(name, {
    budgetName: name,
    scope,
    category: "Cost",
    amount: amountUsd,
    timeGrain: "Monthly",
    timePeriod: { startDate: startOfThisMonthIso() },
    notifications: {
      ActualCostOver80Percent: {
        enabled: true,
        operator: "GreaterThanOrEqualTo",
        threshold: 80,
        contactEmails: alertEmails,
      },
    },
  });
}
