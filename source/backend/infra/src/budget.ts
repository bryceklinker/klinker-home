import * as pulumi from "@pulumi/pulumi";
import * as consumption from "@pulumi/azure-native/consumption";
import * as resources from "@pulumi/azure-native/resources";

export interface BudgetAlertArgs {
  readonly stack: string;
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

// A technical backstop, not just a configured retention number (see
// observability-design.md's "Cost and retention"): if something drifts --
// retention bumped back up, verbose logging left on, an instrumentation
// bug flooding ingestion -- this surfaces as a notification rather than a
// bill nobody notices for months.
export function createBudgetAlert(args: BudgetAlertArgs): consumption.Budget {
  const { stack, resourceGroup, subscriptionId, amountUsd, alertEmails } = args;
  const scope = pulumi.interpolate`/subscriptions/${subscriptionId}/resourceGroups/${resourceGroup.name}`;

  return new consumption.Budget(`budget-familysync-${stack}`, {
    budgetName: `budget-familysync-${stack}`,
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
