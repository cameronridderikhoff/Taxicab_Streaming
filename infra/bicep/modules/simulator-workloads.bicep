@description('Resource name prefix (project-environment).')
param namePrefix string

@description('Azure region.')
param location string

@description('Container Apps managed environment resource ID.')
param containerAppsEnvironmentId string

@description('Key Vault URI (trailing slash optional; must be a valid vault URL).')
@minLength(12)
param keyVaultUri string

@description('ACR name for AcrPull role scope.')
param acrName string

@description('Key Vault name for Secrets User role scope.')
param keyVaultName string

@description('ACR login server hostname.')
param acrLoginServer string

@description('Full image reference for the trip simulator container.')
param simulatorImage string

@description('Full image reference for the monitoring-tap consumer.')
param monitoringTapImage string

@description('Service Bus topic name for the monitoring consumer.')
param serviceBusTopicName string

@description('Target aggregate simulator message rate (env SIMULATOR_RATE).')
param simulatorRate string = '10'

@description('Simulator batch size env var.')
param simulatorBatchSize string = '1'

@description('Simulator worker concurrency env var.')
param simulatorConcurrency string = '1'

@description('Common tags.')
param tags object

var keyVaultBase = endsWith(keyVaultUri, '/') ? substring(keyVaultUri, 0, length(keyVaultUri) - 1) : keyVaultUri
var iotSecretUrl = '${keyVaultBase}/secrets/iot-device-connection-string'
var sbSecretUrl = '${keyVaultBase}/secrets/servicebus-listen-connection-string'

resource keyVault 'Microsoft.KeyVault/vaults@2023-07-01' existing = {
  name: keyVaultName
}

resource registry 'Microsoft.ContainerRegistry/registries@2023-07-01' existing = {
  name: acrName
}

resource simulatorApp 'Microsoft.App/containerApps@2024-03-01' = {
  name: 'ca-simulator-${namePrefix}'
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    managedEnvironmentId: containerAppsEnvironmentId
    configuration: {
      activeRevisionsMode: 'Single'
      secrets: [
        {
          name: 'iot-device-connection-string'
          keyVaultUrl: iotSecretUrl
          identity: 'system'
        }
      ]
      registries: [
        {
          server: acrLoginServer
          identity: 'system'
        }
      ]
    }
    template: {
      containers: [
        {
          name: 'trip-simulator'
          image: simulatorImage
          env: [
            {
              name: 'IOT_DEVICE_CONNECTION_STRING'
              secretRef: 'iot-device-connection-string'
            }
            {
              name: 'SIMULATOR_RATE'
              value: simulatorRate
            }
            {
              name: 'SIMULATOR_BATCH_SIZE'
              value: simulatorBatchSize
            }
            {
              name: 'SIMULATOR_CONCURRENCY'
              value: simulatorConcurrency
            }
            {
              name: 'SIMULATOR_LOOP'
              value: 'true'
            }
          ]
          resources: {
            cpu: json('0.5')
            memory: '1Gi'
          }
        }
      ]
      scale: {
        minReplicas: 1
        maxReplicas: 1
      }
    }
  }
}

resource monitoringTapApp 'Microsoft.App/containerApps@2024-03-01' = {
  name: 'ca-monitoring-tap-${namePrefix}'
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    managedEnvironmentId: containerAppsEnvironmentId
    configuration: {
      activeRevisionsMode: 'Single'
      secrets: [
        {
          name: 'servicebus-listen-connection-string'
          keyVaultUrl: sbSecretUrl
          identity: 'system'
        }
      ]
      registries: [
        {
          server: acrLoginServer
          identity: 'system'
        }
      ]
    }
    template: {
      containers: [
        {
          name: 'monitoring-tap'
          image: monitoringTapImage
          env: [
            {
              name: 'SERVICEBUS_CONNECTION_STRING'
              secretRef: 'servicebus-listen-connection-string'
            }
            {
              name: 'SERVICEBUS_TOPIC_NAME'
              value: serviceBusTopicName
            }
            {
              name: 'SERVICEBUS_SUBSCRIPTION_NAME'
              value: 'monitoring-tap'
            }
          ]
          resources: {
            cpu: json('0.25')
            memory: '0.5Gi'
          }
        }
      ]
      scale: {
        minReplicas: 1
        maxReplicas: 1
      }
    }
  }
}

resource simulatorAcrPull 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(registry.id, simulatorApp.id, 'AcrPull')
  scope: registry
  properties: {
    roleDefinitionId: subscriptionResourceId(
      'Microsoft.Authorization/roleDefinitions',
      '7f951dda-4ed3-4680-a7ca-43fe172d538d'
    )
    principalId: simulatorApp.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

resource simulatorKvSecrets 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(keyVault.id, simulatorApp.id, 'KV Secrets User')
  scope: keyVault
  properties: {
    roleDefinitionId: subscriptionResourceId(
      'Microsoft.Authorization/roleDefinitions',
      '4633458b-17de-408a-b874-0445c86b69e6'
    )
    principalId: simulatorApp.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

resource tapAcrPull 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(registry.id, monitoringTapApp.id, 'AcrPull')
  scope: registry
  properties: {
    roleDefinitionId: subscriptionResourceId(
      'Microsoft.Authorization/roleDefinitions',
      '7f951dda-4ed3-4680-a7ca-43fe172d538d'
    )
    principalId: monitoringTapApp.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

resource tapKvSecrets 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(keyVault.id, monitoringTapApp.id, 'KV Secrets User')
  scope: keyVault
  properties: {
    roleDefinitionId: subscriptionResourceId(
      'Microsoft.Authorization/roleDefinitions',
      '4633458b-17de-408a-b874-0445c86b69e6'
    )
    principalId: monitoringTapApp.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

output simulatorContainerAppName string = simulatorApp.name
output monitoringTapContainerAppName string = monitoringTapApp.name