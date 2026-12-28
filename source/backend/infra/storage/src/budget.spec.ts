import { describe, expect, it } from "bun:test";
import * as pulumi from "@pulumi/pulumi";
import { promiseOf } from "@family-sync/infra-shared/testing";
import { createBudgetAlert } from "./budget";
import { buildStorageFixture } from "./testing/fixtures";

describe("createBudgetAlert", () => {
  it("alerts at 80% of the configured amount, via the given contact emails", async () => {
    const { recorded, namer, resourceGroup } = await buildStorageFixture("dev");
    const budget = createBudgetAlert({
      namer,
      resourceGroup,
      subscriptionId: pulumi.output("sub-id"),
      amountUsd: 5,
      alertEmails: ["admin@example.com"],
    });
    await promiseOf(budget.id);

    const recordedBudget = recorded.find(
      (r) => r.type === "azure-native:consumption:Budget",
    );
    expect(recordedBudget?.inputs.amount).toBe(5);
    const notifications = recordedBudget?.inputs.notifications as Record<
      string,
      { threshold: number; contactEmails: string[] }
    >;
    const notification = Object.values(notifications)[0];
    expect(notification?.threshold).toBe(80);
    expect(notification?.contactEmails).toEqual(["admin@example.com"]);
  });
});
