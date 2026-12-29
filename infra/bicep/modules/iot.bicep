@description('Resource name prefix (project-environment).')
param namePrefix string

@description('Short suffix for global uniqueness.')
param suffix string

@description('Azure region.')
param location string

@description('Key Vault name for connection string secrets.')
param keyVaultName string

@description('Log Analytics workspace ID for diagnostics.')
param logAnalyticsId string

@description('Service Bus namespace name (for IoT routing endpoint).')
param serviceBusNamespaceName string

@description('Service Bus topic name.')
param serviceBusTopicName string

@description('Resource ID of the topic Send authorization rule (iot-hub-send).')
param serviceBusTopicSendRuleId string

@description('Simulated device identity name (Phase 4 simulator).')
param deviceId string = 'trip-simulator'

@description('Event Hubs consumer group for the Databricks streaming job.')
param databricksConsumerGroup string = 'databricks'

@description('Common tags.')
param tags object

@description('Phase 3: disable public network access (requires private endpoints).')
param restrictPublicNetworkAccess bool = false

// IoT Hub names: alphanumeric and hyphens, globally unique, max 50 chars.
var iotHubName = take('iot-${namePrefix}-${suffix}', 50)

var serviceBusSendKey = listKeys(serviceBusTopicSendRuleId, '2022-10-01-preview').primaryKey
var serviceBusTopicConnectionString = 'Endpoint=sb://${serviceBusNamespaceName}.servicebus.windows.net/;SharedAccessKeyName=iot-hub-send;SharedAccessKey=${serviceBusSendKey};EntityPath=${serviceBusTopicName}'

resource iotHub 'Microsoft.Devices/IotHubs@2023-06-30' = {
  name: iotHubName
  location: location
  tags: tags
  sku: {
    name: 'S1'
    capacity: 1
  }
  properties: {
    publicNetworkAccess: restrictPublicNetworkAccess ? 'Disabled' : 'Enabled'
    eventHubEndpoints: {
      events: {
        retentionTimeInDays: 1
        partitionCount: 4
      }
    }
    routing: {
      endpoints: {
        serviceBusTopics: [
          {
            connectionString: serviceBusTopicConnectionString
            name: 'sb-taxi-trips'
            entityPath: serviceBusTopicName
          }
        ]
      }
      routes: [
        {
          name: 'device-messages-to-servicebus'
          source: 'DeviceMessages'
          endpointNames: [
            'sb-taxi-trips'
          ]
          isEnabled: true
          condition: 'true'
        }
      ]
    }
  }
}

resource simulatorDevice 'Microsoft.Devices/IotHubs/devices@2023-06-30' = {
  parent: iotHub
  name: deviceId
  properties: {}
}

// `existing` here is NOT “already deployed in Azure.” It means: do not CREATE this child in
// this block—only reference it so the consumer group can declare the correct parent type.
// The `events` endpoint is created by eventHubEndpoints.events on the iotHub resource above.
resource eventsEndpoint 'Microsoft.Devices/IotHubs/eventHubEndpoints@2023-06-30' existing = {
  parent: iotHub
  name: 'events'
}

resource databricksConsumerGroupResource 'Microsoft.Devices/IotHubs/eventHubEndpoints/consumerGroups@2023-06-30' = {
  parent: eventsEndpoint
  name: databricksConsumerGroup
  properties: {
    name: databricksConsumerGroup
  }
}

resource iotDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  scope: iotHub
  name: 'diag-iothub'
  properties: {
    workspaceId: logAnalyticsId
    logs: [
      {
        categoryGroup: 'allLogs'
        enabled: true
      }
    ]
    metrics: [
      {
        category: 'AllMetrics'
        enabled: true
      }
    ]
  }
}

var devicePrimaryKey = simulatorDevice.listKeys().primaryKey
var deviceConnectionString = 'HostName=${iotHub.properties.hostName};DeviceId=${deviceId};SharedAccessKey=${devicePrimaryKey}'
var eventHubServiceKey = first(filter(iotHub.listKeys().value, policy => policy.keyName == 'service')).primaryKey
var eventHubConnectionString = 'HostName=${iotHub.properties.hostName};SharedAccessKeyName=service;SharedAccessKey=${eventHubServiceKey}'
// Entity path for the built-in events endpoint (Spark Event Hubs connector).
var eventHubEntityPath = 'messages/events'

resource keyVault 'Microsoft.KeyVault/vaults@2023-07-01' existing = {
  name: keyVaultName
}

resource secretDeviceConnectionString 'Microsoft.KeyVault/vaults/secrets@2023-07-01' = {
  parent: keyVault
  name: 'iot-device-connection-string'
  properties: {
    contentType: 'text/plain'
    value: deviceConnectionString
  }
}

resource secretEventHubConnectionString 'Microsoft.KeyVault/vaults/secrets@2023-07-01' = {
  parent: keyVault
  name: 'iot-eventhub-connection-string'
  properties: {
    contentType: 'text/plain'
    value: eventHubConnectionString
  }
}

resource secretEventHubConsumerGroup 'Microsoft.KeyVault/vaults/secrets@2023-07-01' = {
  parent: keyVault
  name: 'iot-eventhub-consumer-group'
  properties: {
    contentType: 'text/plain'
    value: databricksConsumerGroup
  }
}

resource secretEventHubEntityPath 'Microsoft.KeyVault/vaults/secrets@2023-07-01' = {
  parent: keyVault
  name: 'iot-eventhub-entity-path'
  properties: {
    contentType: 'text/plain'
    value: eventHubEntityPath
  }
}

output iotHubId string = iotHub.id
output iotHubName string = iotHub.name
output iotHubHostName string = iotHub.properties.hostName
output deviceId string = deviceId
output eventHubConsumerGroup string = databricksConsumerGroup
output eventHubEntityPath string = eventHubEntityPath