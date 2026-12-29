# Infrastructure (Bicep)

Infrastructure-as-code for the TaxiCab Streaming project, targeting Azure subscription resources.

Databricks **jobs and notebooks** are not deployed from this folder; see [app/streaming/README.md](../app/streaming/README.md).

## Layout

```
infra/
  bicep/
    main.bicep           # Subscription-scoped root (creates RG + modules)
    modules/
      monitoring.bicep   # Log Analytics workspace
      network.bicep      # VNet, subnets, NSGs
      security.bicep     # Key Vault (RBAC)
      storage.bicep      # ADLS Gen2 storage account
      messaging.bicep    # Service Bus Premium namespace + topic + subscriptions
      iot.bicep              # IoT Hub, simulator device, route -> Service Bus, KV secrets
      databricks.bicep       # Standard workspace (Premium when VNet injection is on)
      private-endpoints.bicep  # Phase 3: PEs + private DNS (Service Bus, KV, Storage, IoT)
      container-apps.bicep   # Phase 3: VNet-integrated Container Apps environment
    parameters/
      dev.bicepparam     # Dev environment parameters
```

Databricks jobs and secret scopes: [app/streaming/README.md](../app/streaming/README.md).

## Phase 1–3 scope

Foundation, **ingestion**, and optional **private networking** (`enablePrivateNetworking` in `main.bicep` / `parameters/dev.bicepparam`):

| When `enablePrivateNetworking = false` | When `true` (Phase 3 / DataOps 01) |
|----------------------------------------|-------------------------------------|
| Public PaaS endpoints for bootstrap | Private endpoints + private DNS on `snet-private-endpoints` |
| Standard Databricks workspace | Premium workspace, VNet injection, no public cluster IPs |
| Simulator subnet without CAE delegation | Container Apps environment on `snet-simulator` |

**Deploy tip**: for a first-time greenfield deploy from a laptop, set `enablePrivateNetworking = false`, deploy, then set `true` and redeploy so Key Vault secrets and routes exist before public access is disabled. `dev.bicepparam` defaults to `true` for the target locked-down architecture.

The simulator app (Phase 4) uses `iot-device-connection-string` from Key Vault and deploys into the Container Apps environment when Phase 3 is enabled.

## Phase 4 – simulator containers

Python apps: [app/simulator](../app/simulator/README.md) (IoT producer) and [app/monitoring_tap](../app/monitoring_tap/README.md) (Service Bus `monitoring-tap` consumer).

1. Deploy foundation (+ optional Phase 3 networking).
2. Build and push images to ACR (`deployWorkloadContainers = true` creates a **Basic** registry):

```bash
ACR_LOGIN="$(az deployment sub show --name taxicab-dev --query properties.outputs.acrLoginServer.value -o tsv)"
az acr login --name "${ACR_LOGIN%%.*}"

docker build -t "$ACR_LOGIN/taxicab-simulator:latest" app/simulator
docker build -t "$ACR_LOGIN/taxicab-monitoring-tap:latest" app/monitoring_tap
docker push "$ACR_LOGIN/taxicab-simulator:latest"
docker push "$ACR_LOGIN/taxicab-monitoring-tap:latest"
```

3. Redeploy Bicep with `deployWorkloadContainers = true`, `enablePrivateNetworking = true`, and image parameters in `parameters/dev.bicepparam`.

Key Vault also stores `servicebus-listen-connection-string` (namespace **Listen** rule `app-listen`) for the monitoring consumer.

## Prerequisites

- Azure CLI, logged in: `az login`
- Bicep CLI (included with Azure CLI 2.59+): `az bicep version`
- Default subscription set: `az account show`

## Usage

```bash
cd infra/bicep

az bicep build --file main.bicep

# Preview changes
az deployment sub what-if \
  --location westeurope \
  --template-file main.bicep \
  --parameters parameters/dev.bicepparam

# Deploy
az deployment sub create \
  --name taxicab-dev \
  --location westeurope \
  --template-file main.bicep \
  --parameters parameters/dev.bicepparam
```

IaC state is ARM itself—subscription [deployment history](https://learn.microsoft.com/azure/azure-resource-manager/templates/deployment-history) records each deploy.

## Phase 5 – CI/CD

[`azure-pipelines.yml`](../azure-pipelines.yml) runs Bicep build/lint, Checkov, Python tests, container builds, subscription **what-if** on PRs, and **create** on `main` using [`parameters/pipeline.bicepparam`](bicep/parameters/pipeline.bicepparam) (`adminPrincipalType = ServicePrincipal` for the pipeline identity).

Setup and stage matrix: [docs/ci-cd.md](../docs/ci-cd.md).

## Tear down

```bash
az group delete --name rg-taxicab-dev --yes --no-wait
```

Premium Service Bus and Log Analytics incur ongoing cost; delete the resource group when idle.