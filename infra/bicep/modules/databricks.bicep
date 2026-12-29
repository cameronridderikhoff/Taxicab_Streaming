@description('Resource name prefix (project-environment).')
param namePrefix string

@description('Short suffix for global uniqueness.')
param suffix string

@description('Azure region.')
param location string

@description('Resource ID of the Databricks-managed resource group (subscription scope).')
param managedResourceGroupId string

@description('ADLS Gen2 storage account name.')
param storageAccountName string

@description('Workspace SKU. Standard is enough for Structured Streaming (PeEx Streaming 02). Premium is required only for VNet injection / no-public-IP (Phase 3).')
@allowed([
  'standard'
  'premium'
])
param workspaceSku string = 'standard'

@description('Enable VNet injection (Phase 3). Requires host and container subnet IDs.')
param enableVnetInjection bool = false

@description('Delegated host subnet resource ID for VNet-injected workspace.')
param databricksHostSubnetId string = ''

@description('Delegated container subnet resource ID for VNet-injected workspace.')
param databricksContainerSubnetId string = ''

@description('Disallow public IPs on cluster nodes (requires VNet injection).')
param enableNoPublicIp bool = false

@description('Common tags.')
param tags object

var workspaceName = 'dbw-${namePrefix}-${suffix}'
var accessConnectorName = 'dbw-ac-${namePrefix}-${suffix}'
// Azure requires Premium before customer-managed VNet / secure cluster connectivity.
var resolvedWorkspaceSku = enableVnetInjection ? 'premium' : workspaceSku

resource storageAccount 'Microsoft.Storage/storageAccounts@2023-05-01' existing = {
  name: storageAccountName
}

// Workspace-scoped managed identity for storage RBAC is modeled as an Access Connector (2024-05-01+).
// See https://learn.microsoft.com/azure/templates/microsoft.databricks/2024-05-01/workspaces
resource accessConnector 'Microsoft.Databricks/accessConnectors@2024-05-01' = {
  name: accessConnectorName
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned'
  }
  properties: {}
}

resource workspace 'Microsoft.Databricks/workspaces@2024-05-01' = {
  name: workspaceName
  location: location
  tags: tags
  sku: {
    name: resolvedWorkspaceSku
  }
  properties: {
    managedResourceGroupId: managedResourceGroupId
    accessConnector: {
      id: accessConnector.id
      identityType: 'SystemAssigned'
    }
    publicNetworkAccess: enableVnetInjection ? 'Disabled' : 'Enabled'
    parameters: enableVnetInjection ? {
      customVirtualNetworkId: {
        value: split(databricksHostSubnetId, '/subnets/')[0]
      }
      customPublicSubnetName: {
        value: last(split(databricksHostSubnetId, '/'))
      }
      customPrivateSubnetName: {
        value: last(split(databricksContainerSubnetId, '/'))
      }
      enableNoPublicIp: {
        value: enableNoPublicIp
      }
    } : {
      enableNoPublicIp: {
        value: false
      }
    }
  }
}

resource storageBlobContributor 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(storageAccount.id, workspace.id, 'dbw-storage-blob')
  scope: storageAccount
  properties: {
    roleDefinitionId: subscriptionResourceId(
      'Microsoft.Authorization/roleDefinitions',
      'ba92f5b4-2d11-453d-a403-e96b0029c9fe'
    )
    principalId: accessConnector.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

output workspaceId string = workspace.id
output workspaceName string = workspace.name
output workspaceUrl string = workspace.properties.workspaceUrl
output workspacePrincipalId string = accessConnector.identity.principalId