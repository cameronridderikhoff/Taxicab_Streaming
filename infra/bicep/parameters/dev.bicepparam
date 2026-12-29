using '../main.bicep'

param project = 'taxicab'
param environment = 'dev'
param location = 'westeurope'

// Service Bus Premium messaging units. Start at 1; bump to 2/4 during the
// PeEx Streaming 01 broker tuning exercise to observe throughput changes.
param servicebusCapacity = 1

// Phase 3 (DataOps 01): set false for a public bootstrap deploy, then redeploy with true.
// Greenfield: can be true if you deploy from a host that resolves private DNS (e.g. jump box in the VNet).
param enablePrivateNetworking = true

// Phase 4 Container Apps: build/push images first, then set deployWorkloadContainers = true.
param deployWorkloadContainers = false
param simulatorImage = ''
param monitoringTapImage = ''