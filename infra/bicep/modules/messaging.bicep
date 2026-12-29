@description('Resource name prefix (project-environment).')
param namePrefix string

@description('Short suffix for global uniqueness.')
param suffix string

@description('Azure region.')
param location string

@description('Service Bus Premium messaging units.')
param capacity int

@description('Log Analytics workspace ID for diagnostics.')
param logAnalyticsId string

@description('Common tags.')
param tags object

@description('Phase 3: disable public network access (requires private endpoints).')
param restrictPublicNetworkAccess bool = false

resource namespace 'Microsoft.ServiceBus/namespaces@2022-10-01-preview' = {
  name: 'sb-${namePrefix}-${suffix}'
  location: location
  tags: tags
  sku: {
    name: 'Premium'
    tier: 'Premium'
    capacity: capacity
  }
  properties: {
    publicNetworkAccess: restrictPublicNetworkAccess ? 'Disabled' : 'Enabled'
    minimumTlsVersion: '1.2'
  }
}

resource tripsTopic 'Microsoft.ServiceBus/namespaces/topics@2022-10-01-preview' = {
  parent: namespace
  name: 'taxi-trips'
  properties: {
    defaultMessageTimeToLive: 'PT1H'
    duplicateDetectionHistoryTimeWindow: 'PT10M'
    requiresDuplicateDetection: true
  }
}

resource fabricStreamSub 'Microsoft.ServiceBus/namespaces/topics/subscriptions@2022-10-01-preview' = {
  parent: tripsTopic
  name: 'fabric-stream'
  properties: {
    maxDeliveryCount: 10
    lockDuration: 'PT30S'
  }
}

resource monitoringTapSub 'Microsoft.ServiceBus/namespaces/topics/subscriptions@2022-10-01-preview' = {
  parent: tripsTopic
  name: 'monitoring-tap'
  properties: {
    maxDeliveryCount: 10
    lockDuration: 'PT30S'
  }
}

// Namespace Listen rule for the monitoring-tap consumer (Phase 4).
resource appListenRule 'Microsoft.ServiceBus/namespaces/AuthorizationRules@2022-10-01-preview' = {
  parent: namespace
  name: 'app-listen'
  properties: {
    rights: [
      'Listen'
    ]
  }
}

// Send-only rule used by IoT Hub message routing to the taxi-trips topic.
resource iotHubSendRule 'Microsoft.ServiceBus/namespaces/topics/authorizationRules@2022-10-01-preview' = {
  parent: tripsTopic
  name: 'iot-hub-send'
  properties: {
    rights: [
      'Send'
    ]
  }
}

resource sbDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  scope: namespace
  name: 'diag-servicebus'
  properties: {
    workspaceId: logAnalyticsId
    logs: [
      {
        category: 'OperationalLogs'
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

output namespaceId string = namespace.id
output namespaceName string = namespace.name
output topicName string = tripsTopic.name
output fabricSubscriptionName string = fabricStreamSub.name
output iotHubSendRuleId string = iotHubSendRule.id
output iotHubSendRuleName string = iotHubSendRule.name
output appListenRuleId string = appListenRule.id
output appListenRuleName string = appListenRule.name