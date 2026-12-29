"""Map NYC yellow taxi CSV rows to JSON trip events consumed by streaming jobs."""

from __future__ import annotations

import json
from typing import Any, Mapping


def row_to_trip_event(row: Mapping[str, Any], row_index: int) -> dict[str, Any]:
    """Transform one CSV dict row into the medallion stream JSON schema."""
    vendor = str(row.get("VendorID", "0")).strip()
    return {
        "trip_id": f"{vendor}-{row_index}",
        "pickup_datetime": _str_field(row, "tpep_pickup_datetime"),
        "dropoff_datetime": _str_field(row, "tpep_dropoff_datetime"),
        "pickup_longitude": _float_field(row, "pickup_longitude"),
        "pickup_latitude": _float_field(row, "pickup_latitude"),
        "dropoff_longitude": _float_field(row, "dropoff_longitude"),
        "dropoff_latitude": _float_field(row, "dropoff_latitude"),
        "fare_amount": _float_field(row, "fare_amount"),
    }


def serialize_trip_event(event: Mapping[str, Any]) -> bytes:
    """UTF-8 JSON payload for IoT Hub / Service Bus bodies."""
    return json.dumps(event, separators=(",", ":"), ensure_ascii=False).encode("utf-8")


def _str_field(row: Mapping[str, Any], key: str) -> str:
    value = row.get(key)
    if value is None or value == "":
        return ""
    return str(value).strip()


def _float_field(row: Mapping[str, Any], key: str) -> float | None:
    value = row.get(key)
    if value is None or value == "":
        return None
    return float(value)
