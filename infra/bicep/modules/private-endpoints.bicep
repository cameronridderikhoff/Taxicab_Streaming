@description('Resource name prefix (project-environment).')
param namePrefix string

@description('Azure region for private endpoint NICs.')
param location string

@description('Subnet resource ID for private endpoints.')
param privateEndpointsSubnetId string

@description('Virtual network resource ID for private DNS zone links.')
param vnetId string

@description('Service Bus namespace resource ID.')
param serviceBusNamespaceId string

@description('Key Vault resource ID.')
param keyVaultId string

@description('Storage account resource ID.')
param storageAccountId string

@description('IoT Hub resource ID.')
param iotHubId string

@description('Common tags.')
param tags object

var storageDnsSuffix = environment().suffixes.storage

resource dnsZoneServiceBus 'Microsoft.Network/privateDnsZones@2020-06-01' = {
  name: 'privatelink.servicebus.windows.net'
  location: 'global'
  tags: tags
}

resource dnsZoneKeyVault 'Microsoft.Network/privateDnsZones@2020-06-01' = {
  name: 'privatelink.vaultcore.azure.net'
  location: 'global'
  tags: tags
}

resource dnsZoneBlob 'Microsoft.Network/privateDnsZones@2020-06-01' = {
  name: 'privatelink.blob.${storageDnsSuffix}'
  location: 'global'
  tags: tags
}

resource dnsZoneDfs 'Microsoft.Network/privateDnsZones@2020-06-01' = {
  name: 'privatelink.dfs.${storageDnsSuffix}'
  location: 'global'
  tags: tags
}

resource dnsZoneIotHub 'Microsoft.Network/privateDnsZones@2020-06-01' = {
  name: 'privatelink.azure-devices.net'
  location: 'global'
  tags: tags
}

resource dnsLinkServiceBus 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2020-06-01' = {
  parent: dnsZoneServiceBus
  name: 'link-${namePrefix}'
  location: 'global'
  properties: {
    virtualNetwork: {
      id: vnetId
    }
    registrationEnabled: false
  }
}

resource dnsLinkKeyVault 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2020-06-01' = {
  parent: dnsZoneKeyVault
  name: 'link-${namePrefix}'
  location: 'global'
  properties: {
    virtualNetwork: {
      id: vnetId
    }
    registrationEnabled: false
  }
}

resource dnsLinkBlob 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2020-06-01' = {
  parent: dnsZoneBlob
  name: 'link-${namePrefix}'
  location: 'global'
  properties: {
    virtualNetwork: {
      id: vnetId
    }
    registrationEnabled: false
  }
}

resource dnsLinkDfs 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2020-06-01' = {
  parent: dnsZoneDfs
  name: 'link-${namePrefix}'
  location: 'global'
  properties: {
    virtualNetwork: {
      id: vnetId
    }
    registrationEnabled: false
  }
}

resource dnsLinkIotHub 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2020-06-01' = {
  parent: dnsZoneIotHub
  name: 'link-${namePrefix}'
  location: 'global'
  properties: {
    virtualNetwork: {
      id: vnetId
    }
    registrationEnabled: false
  }
}

resource peServiceBus 'Microsoft.Network/privateEndpoints@2024-05-01' = {
  name: 'pe-sb-${namePrefix}'
  location: location
  tags: tags
  properties: {
    subnet: {
      id: privateEndpointsSubnetId
    }
    privateLinkServiceConnections: [
      {
        name: 'sb-namespace'
        properties: {
          privateLinkServiceId: serviceBusNamespaceId
          groupIds: [
            'namespace'
          ]
        }
      }
    ]
  }
}

resource peServiceBusDns 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2024-05-01' = {
  parent: peServiceBus
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [
      {
        name: 'sb-dns'
        properties: {
          privateDnsZoneId: dnsZoneServiceBus.id
        }
      }
    ]
  }
}

resource peKeyVault 'Microsoft.Network/privateEndpoints@2024-05-01' = {
  name: 'pe-kv-${namePrefix}'
  location: location
  tags: tags
  properties: {
    subnet: {
      id: privateEndpointsSubnetId
    }
    privateLinkServiceConnections: [
      {
        name: 'kv-vault'
        properties: {
          privateLinkServiceId: keyVaultId
          groupIds: [
            'vault'
          ]
        }
      }
    ]
  }
}

resource peKeyVaultDns 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2024-05-01' = {
  parent: peKeyVault
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [
      {
        name: 'kv-dns'
        properties: {
          privateDnsZoneId: dnsZoneKeyVault.id
        }
      }
    ]
  }
}

resource peStorageBlob 'Microsoft.Network/privateEndpoints@2024-05-01' = {
  name: 'pe-st-blob-${namePrefix}'
  location: location
  tags: tags
  properties: {
    subnet: {
      id: privateEndpointsSubnetId
    }
    privateLinkServiceConnections: [
      {
        name: 'st-blob'
        properties: {
          privateLinkServiceId: storageAccountId
          groupIds: [
            'blob'
          ]
        }
      }
    ]
  }
}

resource peStorageBlobDns 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2024-05-01' = {
  parent: peStorageBlob
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [
      {
        name: 'blob-dns'
        properties: {
          privateDnsZoneId: dnsZoneBlob.id
        }
      }
    ]
  }
}

resource peStorageDfs 'Microsoft.Network/privateEndpoints@2024-05-01' = {
  name: 'pe-st-dfs-${namePrefix}'
  location: location
  tags: tags
  properties: {
    subnet: {
      id: privateEndpointsSubnetId
    }
    privateLinkServiceConnections: [
      {
        name: 'st-dfs'
        properties: {
          privateLinkServiceId: storageAccountId
          groupIds: [
            'dfs'
          ]
        }
      }
    ]
  }
}

resource peStorageDfsDns 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2024-05-01' = {
  parent: peStorageDfs
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [
      {
        name: 'dfs-dns'
        properties: {
          privateDnsZoneId: dnsZoneDfs.id
        }
      }
    ]
  }
}

resource peIotHub 'Microsoft.Network/privateEndpoints@2024-05-01' = {
  name: 'pe-iot-${namePrefix}'
  location: location
  tags: tags
  properties: {
    subnet: {
      id: privateEndpointsSubnetId
    }
    privateLinkServiceConnections: [
      {
        name: 'iot-hub'
        properties: {
          privateLinkServiceId: iotHubId
          groupIds: [
            'iotHub'
          ]
        }
      }
    ]
  }
}

resource peIotHubDns 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2024-05-01' = {
  parent: peIotHub
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [
      {
        name: 'iot-dns'
        properties: {
          privateDnsZoneId: dnsZoneIotHub.id
        }
      }
    ]
  }
}

output serviceBusPrivateEndpointId string = peServiceBus.id
output keyVaultPrivateEndpointId string = peKeyVault.id
output iotHubPrivateEndpointId string = peIotHub.id