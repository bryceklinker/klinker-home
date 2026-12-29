export type InfraLayer = "storage" | "compute";

export type ResourceKind =
  | "resource-group"
  | "key-vault"
  | "log-analytics-workspace"
  | "budget"
  | "web-pubsub"
  | "container-apps-environment"
  | "container-app-api"
  | "container-app-relay";

interface ResourceKindSpec {
  readonly layer: InfraLayer;
  readonly abbreviation: string;
  readonly workload?: string;
}

// Abbreviations follow the Cloud Adoption Framework:
// https://learn.microsoft.com/en-us/azure/cloud-adoption-framework/ready/azure-best-practices/resource-abbreviations
// "budget" has no CAF entry; extended consistently with the rest.
const RESOURCE_KINDS: Record<ResourceKind, ResourceKindSpec> = {
  "resource-group": { layer: "storage", abbreviation: "rg" },
  "key-vault": { layer: "storage", abbreviation: "kv" },
  "log-analytics-workspace": { layer: "storage", abbreviation: "log" },
  budget: { layer: "storage", abbreviation: "budget" },
  "web-pubsub": { layer: "compute", abbreviation: "wps" },
  "container-apps-environment": { layer: "compute", abbreviation: "cae" },
  "container-app-api": { layer: "compute", abbreviation: "ca", workload: "api" },
  "container-app-relay": { layer: "compute", abbreviation: "ca", workload: "relay" },
};

export class ResourceNamer {
  constructor(
    private readonly environment: string,
    private readonly layer: InfraLayer,
  ) {}

  name(kind: ResourceKind): string {
    const spec = RESOURCE_KINDS[kind];
    if (spec.layer !== this.layer) {
      throw new Error(
        `"${kind}" belongs to the "${spec.layer}" layer, not the "${this.layer}" layer this namer was built for`,
      );
    }
    return [spec.abbreviation, "familysync", spec.workload, this.environment]
      .filter((segment): segment is string => Boolean(segment))
      .join("-");
  }
}
