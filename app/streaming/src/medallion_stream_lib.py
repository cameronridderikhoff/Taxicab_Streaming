"""Pure helpers for the medallion job (tested in CI without PySpark)."""

from __future__ import annotations

import argparse

TRIP_FIELD_NAMES = (
    "trip_id",
    "pickup_datetime",
    "dropoff_datetime",
    "pickup_longitude",
    "pickup_latitude",
    "dropoff_longitude",
    "dropoff_latitude",
    "fare_amount",
)


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Taxicab medallion structured streaming job"
    )
    parser.add_argument(
        "--secret-scope", default="taxicab-kv", help="Databricks secret scope name"
    )
    parser.add_argument(
        "--storage-account", required=True, help="ADLS Gen2 storage account name"
    )
    parser.add_argument(
        "--filesystem", default="processed", help="ADLS container / filesystem"
    )
    parser.add_argument(
        "--trigger-interval",
        default="10 seconds",
        help="Structured Streaming trigger interval",
    )
    parser.add_argument(
        "--max-events-per-trigger",
        default="10000",
        help="Source maxEventsPerTrigger cap",
    )
    parser.add_argument(
        "--watermark-delay",
        default="10 minutes",
        help="Watermark for silver aggregations",
    )
    parser.add_argument(
        "--shuffle-partitions",
        default="8",
        help="spark.sql.shuffle.partitions for this session",
    )
    return parser.parse_args(argv)


def build_eventhub_connection_string(connection_string: str, entity_path: str) -> str:
    """Merge IoT EH-compatible connection string with entity path when missing."""
    if "EntityPath=" in connection_string:
        return connection_string
    return f"{connection_string};EntityPath={entity_path}"
