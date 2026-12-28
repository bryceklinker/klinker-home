import { describe, expect, it } from "bun:test";
import * as pulumi from "@pulumi/pulumi";
import { createApiContainerApp, createRelayContainerApp } from "./container-apps";
import { buildBaseFixture, buildTestSettings } from "./testing/fixtures";
import { promiseOf, type RecordedResource } from "./testing/pulumi-mocks";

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

describe("createApiContainerApp / createRelayContainerApp", () => {
  it("both scale to zero (minReplicas: 0)", async () => {
    const { recorded, environment, keyVault, resourceGroup } =
      await buildBaseFixture("dev");
    const settings = buildTestSettings({ stack: "dev" });
    const context = {
      stack: "dev",
      resourceGroup,
      location: "eastus2",
      environment,
      settings,
      keyVault,
    };

    const apiApp = createApiContainerApp(context);
    const relayApp = createRelayContainerApp({
      ...context,
      webPubSubConnectionString: MOCK_WEB_PUB_SUB_CONNECTION_STRING,
      familyId: settings.familyId,
    });
    await Promise.all([promiseOf(apiApp.id), promiseOf(relayApp.id)]);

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
    const { recorded, environment, keyVault, resourceGroup } =
      await buildBaseFixture("dev");
    const settings = buildTestSettings({ stack: "dev" });
    const context = {
      stack: "dev",
      resourceGroup,
      location: "eastus2",
      environment,
      settings,
      keyVault,
    };

    const apiApp = createApiContainerApp(context);
    const relayApp = createRelayContainerApp({
      ...context,
      webPubSubConnectionString: MOCK_WEB_PUB_SUB_CONNECTION_STRING,
      familyId: settings.familyId,
    });
    await Promise.all([promiseOf(apiApp.id), promiseOf(relayApp.id)]);

    const apiInputs = findContainerApp(recorded, "ca-familysync-api-dev").inputs;
    const relayInputs = findContainerApp(recorded, "ca-familysync-relay-dev").inputs;
    expect((apiInputs.identity as { type: string }).type).toBe("SystemAssigned");
    expect((relayInputs.identity as { type: string }).type).toBe("SystemAssigned");
  });

  it("wires ALLOW_TEST_AUTH/TEST_AUTH_SECRET onto the api app's env on the dev stack when requested", async () => {
    const { recorded, environment, keyVault, resourceGroup } =
      await buildBaseFixture("dev");
    const settings = buildTestSettings({ stack: "dev", allowTestAuthRequested: true });
    const context = {
      stack: "dev",
      resourceGroup,
      location: "eastus2",
      environment,
      settings,
      keyVault,
    };

    const apiApp = createApiContainerApp(context);
    await promiseOf(apiApp.id);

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
    const { recorded, environment, keyVault, resourceGroup } =
      await buildBaseFixture("prod");
    const settings = buildTestSettings({ stack: "prod", allowTestAuthRequested: false });
    const context = {
      stack: "prod",
      resourceGroup,
      location: "eastus2",
      environment,
      settings,
      keyVault,
    };

    const apiApp = createApiContainerApp(context);
    await promiseOf(apiApp.id);

    const inputs = findContainerApp(recorded, "ca-familysync-api-prod").inputs;
    expect(envEntry(inputs, "ALLOW_TEST_AUTH")).toBeUndefined();
    expect(envEntry(inputs, "TEST_AUTH_SECRET")).toBeUndefined();
  });

  it("refuses to build the api app at all if ALLOW_TEST_AUTH is requested on the prod stack", async () => {
    const { environment, keyVault, resourceGroup } = await buildBaseFixture("prod");
    const settings = buildTestSettings({ stack: "prod", allowTestAuthRequested: true });
    const context = {
      stack: "prod",
      resourceGroup,
      location: "eastus2",
      environment,
      settings,
      keyVault,
    };

    expect(() => createApiContainerApp(context)).toThrow(/dev/i);
  });
});
