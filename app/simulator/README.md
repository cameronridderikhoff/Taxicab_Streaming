# Trip event simulator (Phase 4)

Replays NYC yellow taxi CSV rows as JSON telemetry to **IoT Hub** using the `azure-iot-device` SDK. IoT Hub message routing fans the same events to **Service Bus** (`taxi-trips` topic) for pub/sub exercises.

## Layout

```
app/simulator/
  taxicab_simulator/     # events transform + async producer
  fixtures/              # small CSV bundled in the container image
  tests/
  Dockerfile
  requirements.txt
```

## Local run

```bash
cd app/simulator
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt

export IOT_DEVICE_CONNECTION_STRING="$(az keyvault secret show \
  --vault-name <kv-name> --name iot-device-connection-string --query value -o tsv)"

# Optional: point at full Kaggle extract under repo .data/
export SIMULATOR_CSV_PATH="../../.data/yellow_tripdata_2016-01.csv"
export SIMULATOR_RATE=50
export SIMULATOR_BATCH_SIZE=10
export SIMULATOR_CONCURRENCY=2

python -m taxicab_simulator.producer
```

### Tuning knobs (Streaming 03 / 01 producer side)

| Env var | Default | Purpose |
|---------|---------|---------|
| `SIMULATOR_RATE` | `10` | Target **aggregate** messages per second |
| `SIMULATOR_BATCH_SIZE` | `1` | Rows per send burst per worker |
| `SIMULATOR_CONCURRENCY` | `1` | Parallel async workers |
| `SIMULATOR_MAX_ROWS` | (all) | Cap rows per CSV pass |
| `SIMULATOR_LOOP` | `true` | Loop CSV for sustained load |
| `SIMULATOR_CSV_PATH` | image sample path | Source file |

## Tests

```bash
cd app/simulator && pytest
```

## Container image

```bash
cd app/simulator
docker build -t taxicab-simulator:local .
docker run --rm -e IOT_DEVICE_CONNECTION_STRING="$IOT_DEVICE_CONNECTION_STRING" taxicab-simulator:local
```

Push to ACR and set `simulatorImage` in Bicep when deploying Container Apps (see [infra/README.md](../../infra/README.md)).

## Monitoring tap

The **monitoring-tap** consumer lives in [../monitoring_tap/README.md](../monitoring_tap/README.md) and proves fan-out from the same Service Bus topic.