# CI/CD (Phase 5 / DataOps 02)

Azure DevOps pipeline: [`azure-pipelines.yml`](../azure-pipelines.yml).

## State model

There is no remote Terraform-style state file. **Azure Resource Manager** holds live resource definitions. Each `az deployment sub create` appends to [subscription deployment history](https://learn.microsoft.com/azure/azure-resource-manager/templates/deployment-history) under a stable name (`taxicab-dev`). Pull requests run **what-if** against current ARM; merges to `main` run **create** (incremental).

## Pipeline stages

| Stage | PR | Nightly schedule | `main` push |
|-------|----|------------------|-------------|
| Validate (Bicep lint, Checkov, black, pytest, docker build) | Yes | Yes | Yes |
| What-if | Yes | Yes | No |
| Build/push images + bootstrap ACR | No | No | Yes |
| Deploy infra (`environment: taxicab-dev`) | No | No | Yes (optional approval) |
| Databricks bundle validate/deploy | No | No | Yes |
| Release notes artifact | No | No | On `v*` tags only |

## One-time Azure DevOps setup

1. **Service connection** — Create an Azure Resource Manager service connection named `taxicab-azure` (or change `azureServiceConnection` in the YAML). Grant the service principal **Contributor** on the subscription or at least `rg-taxicab-dev`.
2. **Environment** — Create a pipeline environment `taxicab-dev` and add an approval check if you want a manual gate before infra deploy.
3. **Key Vault RBAC** — Pipeline deploys use [`infra/bicep/parameters/pipeline.bicepparam`](../infra/bicep/parameters/pipeline.bicepparam) with `adminPrincipalType = ServicePrincipal` so the deploying identity receives **Key Vault Secrets Officer** via Bicep (`deployer().objectId`).
4. **Databricks** — Grant the Databricks first-party enterprise app **Key Vault Secrets User** on the project vault (see [app/streaming/README.md](../app/streaming/README.md)). Ensure the pipeline identity can use the workspace (Azure CLI auth). Set `enableDatabricksDeploy` to `false` in the YAML variable block until KV + workspace RBAC are in place.
5. **Private networking** — `pipeline.bicepparam` defaults to `enablePrivateNetworking = true`. First-time bootstrap from Microsoft-hosted agents may require a temporary `false`, deploy, then flip to `true` (see [infra/README.md](../infra/README.md)).

## Parameters

Pipeline UI parameters:

- **Deploy infrastructure** — skip ARM create on `main` while still running Validate.
- **Deploy Databricks bundle** — skip bundle deploy after infra.

## Release notes and monitoring

- Tag builds (`v*`) publish a `release-notes` artifact from [`scripts/ci/release-notes.sh`](../scripts/ci/release-notes.sh).
- Test results are published from pytest JUnit output for **Pipelines → Tests** analytics.
- Configure branch policies on `main` (build validation + optional what-if required). Add email or Teams notifications on the `taxicab-dev` environment or pipeline completion in Project settings.

## Local parity

```bash
az bicep build --file infra/bicep/main.bicep
az bicep lint --file infra/bicep/main.bicep
pip install -r requirements-dev.txt -r app/simulator/requirements.txt
black --check app/simulator app/monitoring_tap app/streaming
PYTHONPATH=app/simulator pytest app/simulator/tests
PYTHONPATH=app/streaming/src pytest app/streaming/tests
checkov -d infra/bicep --framework bicep --config-file .checkov.yaml --quiet
checkov -f app/simulator/Dockerfile -f app/monitoring_tap/Dockerfile --framework dockerfile --config-file .checkov.yaml --quiet
```