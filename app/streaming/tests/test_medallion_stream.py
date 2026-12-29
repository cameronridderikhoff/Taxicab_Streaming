"""Unit tests for streaming job helpers (no Spark cluster required in CI).

When this app is packaged as a Databricks wheel, keep pure logic in medallion_stream_lib
and run the same tests in CI; reserve cluster-only checks for manual or scheduled runs.
"""

import json
from pathlib import Path
import sys

import pytest

_SRC = Path(__file__).resolve().parents[1] / "src"
sys.path.insert(0, str(_SRC))

import medallion_stream_lib as lib  # noqa: E402


def test_parse_args_defaults():
    argv = ["--storage-account", "sttest"]
    args = lib.parse_args(argv)
    assert args.storage_account == "sttest"
    assert args.secret_scope == "taxicab-kv"
    assert args.filesystem == "processed"
    assert args.trigger_interval == "10 seconds"
    assert args.max_events_per_trigger == "10000"
    assert args.watermark_delay == "10 minutes"
    assert args.shuffle_partitions == "8"


def test_parse_args_custom_knobs():
    argv = [
        "--storage-account",
        "sttest",
        "--trigger-interval",
        "5 seconds",
        "--max-events-per-trigger",
        "500",
        "--shuffle-partitions",
        "16",
    ]
    args = lib.parse_args(argv)
    assert args.trigger_interval == "5 seconds"
    assert args.max_events_per_trigger == "500"
    assert args.shuffle_partitions == "16"


def test_build_eventhub_connection_string_appends_entity_path():
    base = "Endpoint=sb://hub.servicebus.windows.net/;SharedAccessKeyName=r;SharedAccessKey=k"
    result = lib.build_eventhub_connection_string(base, "my-hub")
    assert result.endswith(";EntityPath=my-hub")
    assert "EntityPath=my-hub" in result


def test_build_eventhub_connection_string_preserves_existing_entity_path():
    full = "Endpoint=sb://x/;SharedAccessKeyName=r;SharedAccessKey=k;EntityPath=already"
    result = lib.build_eventhub_connection_string(full, "ignored")
    assert result == full


def test_trip_field_names_match_simulator_payload():
    sample = {
        "trip_id": "t1",
        "pickup_datetime": "2024-01-01T00:00:00",
        "dropoff_datetime": "2024-01-01T00:15:00",
        "pickup_longitude": -73.98,
        "pickup_latitude": 40.75,
        "dropoff_longitude": -73.99,
        "dropoff_latitude": 40.76,
        "fare_amount": 12.5,
    }
    assert set(sample.keys()) == set(lib.TRIP_FIELD_NAMES)


def test_parse_envelope_maps_json_fields():
    pytest.importorskip("pyspark")
    import medallion_stream as job  # noqa: E402
    from pyspark.sql import SparkSession

    spark = SparkSession.builder.master("local[1]").appName("test").getOrCreate()
    try:
        body = json.dumps(
            {
                "trip_id": "t1",
                "pickup_datetime": "2024-01-01",
                "dropoff_datetime": "2024-01-02",
                "pickup_longitude": 1.0,
                "pickup_latitude": 2.0,
                "dropoff_longitude": 3.0,
                "dropoff_latitude": 4.0,
                "fare_amount": 9.5,
            }
        )
        raw = spark.createDataFrame([(body.encode(),)], ["body"])
        parsed = job.parse_envelope(raw).collect()[0]
        assert parsed.trip_id == "t1"
        assert parsed.fare_amount == 9.5
    finally:
        spark.stop()
