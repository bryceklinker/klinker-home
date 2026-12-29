import { describe, expect, it } from "bun:test";
import * as pulumi from "@pulumi/pulumi";
import { promiseOf, type RecordedResource } from "@family-sync/infra-shared/testing";
import { createApiContainerApp } from "./api-container-app";
import { createRelayContainerApp } from "./relay-container-app";
import { buildComputeFixture, buildTestSettings } from "./testing/fixtures";

const MOCK_WEB_PUB_SUB_CONNECTION_STRING = pulumi.output("mock-connection-string");

function findContainerApp(recorded: RecordedResource[], name: string) {
  const match = recorded.find(
    (r) => r.type === "azure-native:app:ContainerApp" && r.name === name,
  );
  if (!match) throw new Error(`no recorded ContainerApp named "${name}"`);
  return match;
}

interface RecordedEnvVar {
  readonly name: string;
  readonly value?: string;
  readonly secretRef?: string;
}

function envEntry(
  inputs: Record<string, unknown>,
  envName: string,
): RecordedEnvVar | undefined {
  const template = inputs.template as { containers: { env: RecordedEnvVar[] }[] };
  return template.containers[0]?.env.find((e) => e.name === envName);
}

async function buildBothApps(
  stack: string,
  settingsOverrides: Partial<Parameters<typeof buildTestSettings>[0]> = {},
) {
  const fixture = await buildComputeFixture(stack);
  const settings = buildTestSettings({ stack, ...settingsOverrides });
  const context = {
    namer: fixture.computeNamer,
    resourceGroupName: fixture.resourceGroup.name,
    location: fixture.resourceGroup.location,
    environment: fixture.environment,
    settings,
    keyVault: fixture.keyVault,
  };
  const relayApp = createRelayContainerApp({
    ...context,
    webPubSubConnectionString: MOCK_WEB_PUB_SUB_CONNECTION_STRING,
    familyId: settings.familyId,
  });
  const apiApp = createApiContainerApp(context);
  await Promise.all([promiseOf(apiApp.id), promiseOf(relayApp.id)]);
  return { recorded: fixture.recorded, apiApp, relayApp };
}

describe("createApiContainerApp / createRelayContainerApp", () => {
  it("both scale to zero (minReplicas: 0)", async () => {
    const { recorded } = await buildBothApps("dev");

    const apiInputs = findContainerApp(recorded, "ca-familysync-api-dev").inputs;
    const relayInputs = findContainerApp(recorded, "ca-familysync-relay-dev").inputs;
    expect(
      (apiInputs.template as { scale: { minReplicas: number } }).scale.minReplicas,
    ).toBe(0);
    expect(
      (relayInputs.template as { scale: { minReplicas: number } }).scale.minReplicas,
    ).toBe(0);
  });

  it("both get a system-assigned managed identity", async () => {
    const { recorded } = await buildBothApps("dev");

    const apiInputs = findContainerApp(recorded, "ca-familysync-api-dev").inputs;
    const relayInputs = findContainerApp(recorded, "ca-familysync-relay-dev").inputs;
    expect((apiInputs.identity as { type: string }).type).toBe("SystemAssigned");
    expect((relayInputs.identity as { type: string }).type).toBe("SystemAssigned");
  });

  it("wires ALLOW_TEST_AUTH/TEST_AUTH_SECRET onto the api app's env on the dev stack when requested", async () => {
    const { recorded } = await buildBothApps("dev", { allowTestAuthRequested: true });

    const inputs = findContainerApp(recorded, "ca-familysync-api-dev").inputs;
    expect(envEntry(inputs, "ALLOW_TEST_AUTH")).toEqual({
      name: "ALLOW_TEST_AUTH",
      value: "true",
    });
    expect(envEntry(inputs, "TEST_AUTH_SECRET")).toEqual({
      name: "TEST_AUTH_SECRET",
      secretRef: "test-auth-secret",
    });
  });

  it("never wires ALLOW_TEST_AUTH onto the api app's env on the prod stack", async () => {
    const { recorded } = await buildBothApps("prod", { allowTestAuthRequested: false });

    const inputs = findContainerApp(recorded, "ca-familysync-api-prod").inputs;
    expect(envEntry(inputs, "ALLOW_TEST_AUTH")).toBeUndefined();
    expect(envEntry(inputs, "TEST_AUTH_SECRET")).toBeUndefined();
  });

  it("refuses to build the api app at all if ALLOW_TEST_AUTH is requested on the prod stack", async () => {
    await expect(buildBothApps("prod", { allowTestAuthRequested: true })).rejects.toThrow(
      /dev/i,
    );
  });
});
