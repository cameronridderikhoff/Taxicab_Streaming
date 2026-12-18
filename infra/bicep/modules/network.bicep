@description('Resource name prefix (project-environment).')
param namePrefix string

@description('Azure region.')
param location string

@description('VNet CIDR.')
param addressSpace string

@description('Phase 3: Databricks subnets, Container Apps delegation, tighter NSG rules.')
param enablePrivateNetworking bool = false

@description('Common tags.')
param tags object

var vnetAllowInboundRule = [
  {
    name: 'AllowVnetInbound'
    properties: {
      priority: 100
      direction: 'Inbound'
      access: 'Allow'
      protocol: '*'
      sourcePortRange: '*'
      destinationPortRange: '*'
      sourceAddressPrefix: 'VirtualNetwork'
      destinationAddressPrefix: 'VirtualNetwork'
    }
  }
]

var denyInternetInboundRule = [
  {
    name: 'DenyInternetInbound'
    properties: {
      priority: 4000
      direction: 'Inbound'
      access: 'Deny'
      protocol: '*'
      sourcePortRange: '*'
      destinationPortRange: '*'
      sourceAddressPrefix: 'Internet'
      destinationAddressPrefix: '*'
    }
  }
]

var simulatorSecurityRules = enablePrivateNetworking
  ? concat(vnetAllowInboundRule, denyInternetInboundRule)
  : denyInternetInboundRule

var containerAppsDelegation = [
  {
    name: 'Microsoft.App.environments'
    properties: {
      serviceName: 'Microsoft.App/environments'
    }
  }
]

var databricksDelegation = [
  {
    name: 'Microsoft.Databricks.workspaces'
    properties: {
      serviceName: 'Microsoft.Databricks/workspaces'
    }
  }
]

resource vnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: 'vnet-${namePrefix}'
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        addressSpace
      ]
    }
  }
}

resource nsgSimulator 'Microsoft.Network/networkSecurityGroups@2024-05-01' = {
  name: 'nsg-simulator-${namePrefix}'
  location: location
  tags: tags
  properties: {
    securityRules: simulatorSecurityRules
  }
}

resource nsgManagement 'Microsoft.Network/networkSecurityGroups@2024-05-01' = {
  name: 'nsg-management-${namePrefix}'
  location: location
  tags: tags
  properties: {
    securityRules: enablePrivateNetworking ? concat(vnetAllowInboundRule, denyInternetInboundRule) : denyInternetInboundRule
  }
}

resource nsgPrivateEndpoints 'Microsoft.Network/networkSecurityGroups@2024-05-01' = if (enablePrivateNetworking) {
  name: 'nsg-private-endpoints-${namePrefix}'
  location: location
  tags: tags
  properties: {
    securityRules: concat(vnetAllowInboundRule, denyInternetInboundRule)
  }
}

resource nsgDatabricks 'Microsoft.Network/networkSecurityGroups@2024-05-01' = if (enablePrivateNetworking) {
  name: 'nsg-databricks-${namePrefix}'
  location: location
  tags: tags
  properties: {
    securityRules: concat(vnetAllowInboundRule, denyInternetInboundRule)
  }
}

resource simulatorSubnet 'Microsoft.Network/virtualNetworks/subnets@2024-05-01' = {
  parent: vnet
  name: 'snet-simulator'
  properties: {
    addressPrefix: cidrSubnet(addressSpace, 8, 1)
    networkSecurityGroup: {
      id: nsgSimulator.id
    }
    delegations: enablePrivateNetworking ? containerAppsDelegation : []
  }
}

resource privateEndpointsSubnet 'Microsoft.Network/virtualNetworks/subnets@2024-05-01' = {
  parent: vnet
  name: 'snet-private-endpoints'
  properties: union(
    {
      addressPrefix: cidrSubnet(addressSpace, 8, 2)
      privateEndpointNetworkPolicies: 'Enabled'
    },
    enablePrivateNetworking
      ? {
          networkSecurityGroup: {
            id: nsgPrivateEndpoints!.id
          }
        }
      : {}
  )
}

resource managementSubnet 'Microsoft.Network/virtualNetworks/subnets@2024-05-01' = {
  parent: vnet
  name: 'snet-management'
  properties: {
    addressPrefix: cidrSubnet(addressSpace, 8, 3)
    networkSecurityGroup: {
      id: nsgManagement.id
    }
  }
}

resource databricksHostSubnet 'Microsoft.Network/virtualNetworks/subnets@2024-05-01' = if (enablePrivateNetworking) {
  parent: vnet
  name: 'snet-databricks-public'
  properties: {
    addressPrefix: cidrSubnet(addressSpace, 8, 4)
    delegations: databricksDelegation
    networkSecurityGroup: {
      id: nsgDatabricks!.id
    }
  }
}

resource databricksContainerSubnet 'Microsoft.Network/virtualNetworks/subnets@2024-05-01' = if (enablePrivateNetworking) {
  parent: vnet
  name: 'snet-databricks-private'
  properties: {
    addressPrefix: cidrSubnet(addressSpace, 8, 5)
    delegations: databricksDelegation
    networkSecurityGroup: {
      id: nsgDatabricks!.id
    }
  }
}

output vnetId string = vnet.id
output vnetName string = vnet.name
output subnetIds object = {
  simulator: simulatorSubnet.id
  private_endpoints: privateEndpointsSubnet.id
  management: managementSubnet.id
  databricks_host: enablePrivateNetworking ? databricksHostSubnet!.id : ''
  databricks_container: enablePrivateNetworking ? databricksContainerSubnet!.id : ''
}
output databricksHostSubnetId string = enablePrivateNetworking ? databricksHostSubnet!.id : ''
output databricksContainerSubnetId string = enablePrivateNetworking ? databricksContainerSubnet!.id : ''