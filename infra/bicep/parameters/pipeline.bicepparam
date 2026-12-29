using '../main.bicep'

param project = 'taxicab'
param environment = 'dev'
param location = 'westeurope'
param servicebusCapacity = 1
param enablePrivateNetworking = true
param deployWorkloadContainers = false
param simulatorImage = ''
param monitoringTapImage = ''

// Deploying identity is the pipeline service principal (ARM deployer object ID).
param adminPrincipalType = 'ServicePrincipal'