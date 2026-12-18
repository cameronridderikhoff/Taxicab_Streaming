@description('Resource name prefix (project-environment).')
param namePrefix string

@description('Azure region.')
param location string

@description('VNet-integrated infrastructure subnet (delegated to Microsoft.App/environments).')
param infrastructureSubnetId string

@description('Log Analytics workspace resource ID for Container Apps logs.')
param logAnalyticsWorkspaceId string

@description('Common tags.')
param tags object

var environmentName = 'cae-${namePrefix}'
var logAnalyticsName = last(split(logAnalyticsWorkspaceId, '/'))

resource logAnalytics 'Microsoft.OperationalInsights/workspaces@2023-09-01' existing = {
  name: logAnalyticsName
}

var logAnalyticsKeys = listKeys(logAnalyticsWorkspaceId, '2023-09-01')

resource managedEnvironment 'Microsoft.App/managedEnvironments@2024-03-01' = {
  name: environmentName
  location: location
  tags: tags
  properties: {
    vnetConfiguration: {
      infrastructureSubnetId: infrastructureSubnetId
    }
    appLogsConfiguration: {
      destination: 'log-analytics'
      logAnalyticsConfiguration: {
        customerId: logAnalytics.properties.customerId
        sharedKey: logAnalyticsKeys.primarySharedKey
      }
    }
  }
}

output containerAppsEnvironmentId string = managedEnvironment.id
output containerAppsEnvironmentName string = managedEnvironment.name
output containerAppsEnvironmentDefaultDomain string = managedEnvironment.properties.defaultDomain