import * as resources from "@pulumi/azure-native/resources";
import { ResourceNamer } from "@family-sync/infra-shared";

export function createResourceGroup(
  namer: ResourceNamer,
  location: string,
): resources.ResourceGroup {
  const name = namer.name("resource-group");
  return new resources.ResourceGroup(name, { resourceGroupName: name, location });
}
