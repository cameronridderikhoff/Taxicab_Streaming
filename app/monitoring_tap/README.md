# monitoring-tap consumer (Phase 4)

Subscribes to the `monitoring-tap` subscription on the `taxi-trips` topic and logs received bodies. Use alongside the IoT simulator to show **pub/sub fan-out** (Databricks and this consumer read parallel copies of the stream).

## Local run

```bash
cd app/monitoring_tap
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt

export SERVICEBUS_CONNECTION_STRING="$(az keyvault secret show \
  --vault-name <kv-name> --name servicebus-listen-connection-string --query value -o tsv)"

python -m taxicab_monitoring.consumer
```

Knobs for later Service Bus tuning experiments: `SERVICEBUS_PREFETCH_COUNT`, receive mode is `RECEIVE_AND_DELETE` in code (change for PeekLock comparisons in Phase 6).

## Container

```bash
docker build -t taxicab-monitoring-tap:local .
docker run --rm -e SERVICEBUS_CONNECTION_STRING="$SERVICEBUS_CONNECTION_STRING" taxicab-monitoring-tap:local
```