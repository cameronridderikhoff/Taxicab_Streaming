@description('Key Vault name for application secrets.')
param keyVaultName string

@description('Service Bus namespace name.')
param serviceBusNamespaceName string

@description('Resource ID of the namespace Listen authorization rule (app-listen).')
param serviceBusListenRuleId string

var listenKey = listKeys(serviceBusListenRuleId, '2022-10-01-preview').primaryKey
var serviceBusListenConnectionString = 'Endpoint=sb://${serviceBusNamespaceName}.servicebus.windows.net/;SharedAccessKeyName=app-listen;SharedAccessKey=${listenKey}'

resource keyVault 'Microsoft.KeyVault/vaults@2023-07-01' existing = {
  name: keyVaultName
}

resource secretServiceBusListen 'Microsoft.KeyVault/vaults/secrets@2023-07-01' = {
  parent: keyVault
  name: 'servicebus-listen-connection-string'
  properties: {
    contentType: 'text/plain'
    value: serviceBusListenConnectionString
  }
}