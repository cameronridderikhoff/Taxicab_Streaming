targetScope = 'subscription'

@description('Short project name used as a prefix for resource names.')
param project string = 'taxicab'

@description('Deployment environment (e.g. dev, staging).')
param environment string = 'dev'

@description('Azure region for all resources.')
param location string = 'westeurope'

@description('Service Bus Premium messaging units (1, 2, 4, 8, 16).')
@allowed([
  1
  2
  4
  8
  16
])
param servicebusCapacity int = 1

@description('Databricks workspace SKU (standard unless Phase 3 VNet injection sets Premium automatically).')
@allowed([
  'standard'
  'premium'
])
param databricksWorkspaceSku string = 'standard'

@description('Phase 3 (DataOps 01): private endpoints, public access disabled, Databricks VNet injection, Container Apps env.')
param enablePrivateNetworking bool = false

@description('Phase 4: provision ACR (and Container Apps when images are set). Requires enablePrivateNetworking.')
param deployWorkloadContainers bool = false

@description('Full ACR image ref for the trip simulator (required when deployWorkloadContainers is true).')
param simulatorImage string = ''

@description('Full ACR image ref for the monitoring-tap consumer.')
param monitoringTapImage string = ''

@description('VNet CIDR. Subnets are carved out with /24 prefixes.')
param addressSpace string = '10.20.0.0/16'

@description('Common tags applied to all resources.')
param tags object = {
  project: 'taxicab-streaming'
  managed_by: 'bicep'
  purpose: 'peex-pet-project'
}

@description('Object ID for Key Vault Secrets Officer (defaults to the deploying identity; override for cross-identity CI).')
param adminObjectId string = deployer().objectId

@description('Principal type for Key Vault admin RBAC (use ServicePrincipal when deploying from Azure DevOps).')
@allowed([
  'User'
  'Group'
  'ServicePrincipal'
])
param adminPrincipalType string = 'User'

var namePrefix = '${project}-${environment}'
// Globally-unique resources (storage, key vault, service bus) get a short suffix.
var suffix = take(uniqueString(subscription().id, project, environment, location), 5)
var mergedTags = union(tags, {
  environment: environment
})

resource rg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: 'rg-${namePrefix}'
  location: location
  tags: mergedTags
}

// Databricks managed RG must be declared at subscription scope (not nested under the workload RG).
resource databricksManagedRg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: 'rg-dbw-${namePrefix}-${suffix}'
  location: location
  tags: mergedTags
}

module monitoring 'modules/monitoring.bicep' = {
  scope: rg
  name: 'monitoring-deployment'
  params: {
    namePrefix: namePrefix
    location: location
    tags: mergedTags
  }
}

module network 'modules/network.bicep' = {
  scope: rg
  name: 'network-deployment'
  params: {
    namePrefix: namePrefix
    location: location
    addressSpace: addressSpace
    enablePrivateNetworking: enablePrivateNetworking
    tags: mergedTags
  }
}

module security 'modules/security.bicep' = {
  scope: rg
  name: 'security-deployment'
  params: {
    namePrefix: namePrefix
    suffix: suffix
    location: location
    tenantId: deployer().tenantId
    adminObjectId: adminObjectId
    adminPrincipalType: adminPrincipalType
    logAnalyticsId: monitoring.outputs.workspaceId
    restrictPublicNetworkAccess: enablePrivateNetworking
    tags: mergedTags
  }
}

module storage 'modules/storage.bicep' = {
  scope: rg
  name: 'storage-deployment'
  params: {
    namePrefix: namePrefix
    suffix: suffix
    location: location
    restrictPublicNetworkAccess: enablePrivateNetworking
    tags: mergedTags
  }
}

module messaging 'modules/messaging.bicep' = {
  scope: rg
  name: 'messaging-deployment'
  params: {
    namePrefix: namePrefix
    suffix: suffix
    location: location
    capacity: servicebusCapacity
    logAnalyticsId: monitoring.outputs.workspaceId
    restrictPublicNetworkAccess: enablePrivateNetworking
    tags: mergedTags
  }
}

module appSecrets 'modules/app-secrets.bicep' = {
  scope: rg
  name: 'app-secrets-deployment'
  params: {
    keyVaultName: security.outputs.keyVaultName
    serviceBusNamespaceName: messaging.outputs.namespaceName
    serviceBusListenRuleId: messaging.outputs.appListenRuleId
  }
}

module iot 'modules/iot.bicep' = {
  scope: rg
  name: 'iot-deployment'
  params: {
    namePrefix: namePrefix
    suffix: suffix
    location: location
    keyVaultName: security.outputs.keyVaultName
    logAnalyticsId: monitoring.outputs.workspaceId
    serviceBusNamespaceName: messaging.outputs.namespaceName
    serviceBusTopicName: messaging.outputs.topicName
    serviceBusTopicSendRuleId: messaging.outputs.iotHubSendRuleId
    restrictPublicNetworkAccess: enablePrivateNetworking
    tags: mergedTags
  }
}

module privateEndpoints 'modules/private-endpoints.bicep' = if (enablePrivateNetworking) {
  scope: rg
  name: 'private-endpoints-deployment'
  params: {
    namePrefix: namePrefix
    location: location
    privateEndpointsSubnetId: network.outputs.subnetIds.private_endpoints
    vnetId: network.outputs.vnetId
    serviceBusNamespaceId: messaging.outputs.namespaceId
    keyVaultId: security.outputs.keyVaultId
    storageAccountId: storage.outputs.storageAccountId
    iotHubId: iot.outputs.iotHubId
    tags: mergedTags
  }
}

module databricks 'modules/databricks.bicep' = {
  scope: rg
  name: 'databricks-deployment'
  params: {
    namePrefix: namePrefix
    suffix: suffix
    location: location
    managedResourceGroupId: databricksManagedRg.id
    storageAccountName: storage.outputs.storageAccountName
    workspaceSku: databricksWorkspaceSku
    enableVnetInjection: enablePrivateNetworking
    enableNoPublicIp: enablePrivateNetworking
    databricksHostSubnetId: network.outputs.databricksHostSubnetId
    databricksContainerSubnetId: network.outputs.databricksContainerSubnetId
    tags: mergedTags
  }
}

module acr 'modules/acr.bicep' = if (deployWorkloadContainers) {
  scope: rg
  name: 'acr-deployment'
  params: {
    namePrefix: namePrefix
    suffix: suffix
    location: location
    tags: mergedTags
  }
}

module containerApps 'modules/container-apps.bicep' = if (enablePrivateNetworking) {
  scope: rg
  name: 'container-apps-deployment'
  params: {
    namePrefix: namePrefix
    location: location
    infrastructureSubnetId: network.outputs.subnetIds.simulator
    logAnalyticsWorkspaceId: monitoring.outputs.workspaceId
    tags: mergedTags
  }
}

module simulatorWorkloads 'modules/simulator-workloads.bicep' = if (deployWorkloadContainers && enablePrivateNetworking && !empty(simulatorImage) && !empty(monitoringTapImage)) {
  scope: rg
  name: 'simulator-workloads-deployment'
  params: {
    namePrefix: namePrefix
    location: location
    containerAppsEnvironmentId: containerApps!.outputs.containerAppsEnvironmentId
    keyVaultUri: security.outputs.keyVaultUri
    keyVaultName: security.outputs.keyVaultName
    acrName: acr!.outputs.registryName
    acrLoginServer: acr!.outputs.loginServer
    simulatorImage: simulatorImage
    monitoringTapImage: monitoringTapImage
    serviceBusTopicName: messaging.outputs.topicName
    tags: mergedTags
  }
}

output resourceGroupName string = rg.name
output location string = rg.location
output enablePrivateNetworking bool = enablePrivateNetworking
output vnetId string = network.outputs.vnetId
output subnetIds object = network.outputs.subnetIds
output logAnalyticsWorkspaceId string = monitoring.outputs.workspaceId
output keyVaultUri string = security.outputs.keyVaultUri
output storageAccountName string = storage.outputs.storageAccountName
output servicebusNamespaceName string = messaging.outputs.namespaceName
output servicebusTopicName string = messaging.outputs.topicName
output keyVaultName string = security.outputs.keyVaultName
output keyVaultId string = security.outputs.keyVaultId
output iotHubName string = iot.outputs.iotHubName
output iotHubHostName string = iot.outputs.iotHubHostName
output iotDeviceId string = iot.outputs.deviceId
output databricksWorkspaceUrl string = databricks.outputs.workspaceUrl
output databricksWorkspaceId string = databricks.outputs.workspaceId
output containerAppsEnvironmentName string = enablePrivateNetworking ? containerApps!.outputs.containerAppsEnvironmentName : ''
output acrLoginServer string = deployWorkloadContainers ? acr!.outputs.loginServer : ''
output simulatorContainerAppName string = (deployWorkloadContainers && enablePrivateNetworking && !empty(simulatorImage)) ? simulatorWorkloads!.outputs.simulatorContainerAppName : ''
output monitoringTapContainerAppName string = (deployWorkloadContainers && enablePrivateNetworking && !empty(monitoringTapImage)) ? simulatorWorkloads!.outputs.monitoringTapContainerAppName : ''