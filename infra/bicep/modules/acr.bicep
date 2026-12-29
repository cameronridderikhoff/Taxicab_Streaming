@description('Resource name prefix (project-environment).')
param namePrefix string

@description('Short suffix for global uniqueness (main.bicep always supplies five characters).')
@minLength(5)
@maxLength(5)
param suffix string

@description('Azure region.')
param location string

@description('Common tags.')
param tags object

// ACR names: alphanumeric only, 5-50 characters.
var registryName = toLower(take('acr${replace(namePrefix, '-', '')}${suffix}', 50))

resource registry 'Microsoft.ContainerRegistry/registries@2023-07-01' = {
  name: registryName
  location: location
  tags: tags
  sku: {
    name: 'Basic'
  }
  properties: {
    adminUserEnabled: false
    publicNetworkAccess: 'Enabled'
  }
}

output registryId string = registry.id
output registryName string = registry.name
output loginServer string = registry.properties.loginServer