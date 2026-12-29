# Databricks streaming workload

Azure **subscription resources** (IoT Hub, Databricks workspace, ADLS, Service Bus, networking) live under `infra/bicep/`.

**Workspace configuration**—jobs, clusters, secret scopes, and the Structured Streaming PySpark code—is deployed from this folder with [Databricks Asset Bundles](https://docs.databricks.com/en/dev-tools/bundles/index.html), not Bicep. ARM/Bicep only creates the `Microsoft.Databricks/workspaces` resource; jobs and notebooks are workspace APIs.

## Layout

```
app/streaming/
  databricks.yml              # Bundle: secret scope, job, cluster autoscaling, job parameters
  src/medallion_stream_lib.py # Pure helpers (CI unit tests; wheel-friendly)
  src/medallion_stream.py     # IoT EH-compatible source -> bronze/silver/gold Delta on ADLS
  tests/                      # pytest for CLI helpers and schema (CI); optional pyspark local test
  config/dev.example.env      # Template for bundle variables after Bicep deploy
  README.md
```

## 1. Deploy Azure (Bicep)

```bash
cd infra/bicep
az deployment sub create \
  --name taxicab-dev \
  --location westeurope \
  --template-file main.bicep \
  --parameters parameters/dev.bicepparam
```

Collect outputs:

```bash
az deployment sub show --name taxicab-dev \
  --query properties.outputs -o json
```

Map outputs to bundle variables:

| Output | Bundle variable |
|--------|------------------|
| `databricksWorkspaceUrl` | `workspace_host` (prefix with `https://` if omitted) |
| `keyVaultId` | `key_vault_id` |
| `keyVaultUri` | `key_vault_dns` (use full URI, e.g. `https://kv-taxicab-dev-xxxxx.vault.azure.net/`) |
| `storageAccountName` | `storage_account` |

## 2. Key Vault access for the secret scope (one-time per tenant)

The bundle creates a Key Vault–backed secret scope. Azure Databricks must read secrets from Key Vault. With RBAC on the vault, grant **Key Vault Secrets User** to the Databricks enterprise application in your tenant:

```bash
KV_ID="$(az deployment sub show --name taxicab-dev --query properties.outputs.keyVaultId.value -o tsv)"
DBX_SP_OID="$(az ad sp show --id 2ff814a6-3304-4ab8-85cb-cd0e6f879c1d --query id -o tsv)"

az role assignment create \
  --role "Key Vault Secrets User" \
  --assignee-object-id "$DBX_SP_OID" \
  --assignee-principal-type ServicePrincipal \
  --scope "$KV_ID"
```

IoT connection strings are already stored in Key Vault by Bicep (`iot-device-connection-string`, `iot-eventhub-*`).

## 3. Deploy the bundle

Authenticate the Databricks CLI to the workspace (Azure CLI auth or PAT):

```bash
az login
export DATABRICKS_HOST="https://<workspace-host>"
databricks auth login --host "$DATABRICKS_HOST"
```

```bash
cd app/streaming

databricks bundle validate -t dev \
  --var workspace_host="$DATABRICKS_HOST" \
  --var key_vault_id="$KV_ID" \
  --var key_vault_dns="https://<kv-name>.vault.azure.net/" \
  --var storage_account="<storage-account-name>"

databricks bundle deploy -t dev \
  --var workspace_host="$DATABRICKS_HOST" \
  --var key_vault_id="$KV_ID" \
  --var key_vault_dns="https://<kv-name>.vault.azure.net/" \
  --var storage_account="<storage-account-name>"
```

Run the job (manual or scheduled):

```bash
databricks bundle run medallion_stream -t dev
```

### CI / service principal (Phase 5)

See [docs/ci-cd.md](../../docs/ci-cd.md). The [`azure-pipelines.yml`](../../azure-pipelines.yml) deploy stage runs `databricks bundle validate` and `deploy` after Bicep outputs are read from deployment `taxicab-dev`.

- **Bicep**: pipeline uses [`infra/bicep/parameters/pipeline.bicepparam`](../../infra/bicep/parameters/pipeline.bicepparam) with `adminPrincipalType = ServicePrincipal`.
- **Bundle**: Databricks CLI authenticates with `databricks auth login --azure-cli` in the pipeline task.

## Tuning knobs (Streaming 02)

Override at deploy or run time via bundle/job parameters:

| Parameter | Purpose |
|-----------|---------|
| `trigger_interval` | Micro-batch latency vs throughput |
| `max_events_per_trigger` | Source backpressure cap |
| `watermark_delay` | Late-data tolerance (silver path) |
| `shuffle_partitions` | Shuffle parallelism |
| `cluster_min_workers` / `cluster_max_workers` | Job cluster autoscaling bounds |

## Testing

CI runs **black** and **pytest** on `src/` and `tests/`. Tests cover job parameters, Event Hubs connection-string merging, and the trip JSON schema without a Databricks cluster. An optional `test_parse_envelope_maps_json_fields` runs when `pyspark` is installed locally.

If you later package this job as a **Databricks wheel**, keep pure helpers (parsing, connection strings, argparse) in importable modules and reuse the same unit tests. Reserve end-to-end streaming checks (three concurrent queries, Delta checkpoints) for workspace runs—not slow Spark integration in every PR.

## Phase note

The medallion job defines **three concurrent streaming queries** (bronze, silver, gold) in one task—enough to exercise the pipeline for PeEx. You may split these into separate job tasks later for independent scaling or failure isolation.