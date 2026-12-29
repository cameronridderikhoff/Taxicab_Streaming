import json

import pytest

from taxicab_simulator.events import row_to_trip_event, serialize_trip_event


def test_row_to_trip_event_maps_nyc_yellow_schema() -> None:
    row = {
        "VendorID": "2",
        "tpep_pickup_datetime": "2016-01-01 00:00:00",
        "tpep_dropoff_datetime": "2016-01-01 00:01:00",
        "pickup_longitude": "-73.99",
        "pickup_latitude": "40.73",
        "dropoff_longitude": "-73.98",
        "dropoff_latitude": "40.74",
        "fare_amount": "7.5",
    }
    event = row_to_trip_event(row, row_index=42)
    assert event["trip_id"] == "2-42"
    assert event["pickup_datetime"] == "2016-01-01 00:00:00"
    assert event["fare_amount"] == 7.5


def test_row_to_trip_event_missing_vendor_defaults_to_zero() -> None:
    event = row_to_trip_event({}, row_index=7)
    assert event["trip_id"] == "0-7"


def test_row_to_trip_event_empty_numeric_fields_become_none() -> None:
    row = {
        "pickup_longitude": "",
        "fare_amount": None,
    }
    event = row_to_trip_event(row, row_index=0)
    assert event["pickup_longitude"] is None
    assert event["fare_amount"] is None
    assert event["pickup_datetime"] == ""


def test_row_to_trip_event_strips_string_fields() -> None:
    row = {"tpep_pickup_datetime": "  2016-01-01 00:00:00  ", "VendorID": " 1 "}
    event = row_to_trip_event(row, row_index=0)
    assert event["pickup_datetime"] == "2016-01-01 00:00:00"
    assert event["trip_id"] == "1-0"


def test_row_to_trip_event_invalid_fare_raises() -> None:
    with pytest.raises(ValueError):
        row_to_trip_event({"fare_amount": "not-a-number"}, row_index=0)


def test_serialize_trip_event_is_compact_json_utf8() -> None:
    payload = serialize_trip_event(
        {"trip_id": "1-0", "fare_amount": 9.0, "pickup_datetime": "x"}
    )
    data = json.loads(payload.decode("utf-8"))
    assert data["trip_id"] == "1-0"
    assert " " not in payload.decode("utf-8")


def test_serialize_trip_event_preserves_json_null_for_missing_coords() -> None:
    payload = serialize_trip_event(
        {
            "trip_id": "1-0",
            "pickup_datetime": "",
            "dropoff_datetime": "",
            "pickup_longitude": None,
            "pickup_latitude": None,
            "dropoff_longitude": None,
            "dropoff_latitude": None,
            "fare_amount": None,
        }
    )
    data = json.loads(payload.decode("utf-8"))
    assert data["pickup_longitude"] is None
    assert "null" in payload.decode("utf-8")
