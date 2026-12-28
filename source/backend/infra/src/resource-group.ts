import * as resources from "@pulumi/azure-native/resources";

export function createResourceGroup(
  stack: string,
  location: string,
): resources.ResourceGroup {
  const name = `rg-familysync-${stack}`;
  return new resources.ResourceGroup(name, { resourceGroupName: name, location });
}
