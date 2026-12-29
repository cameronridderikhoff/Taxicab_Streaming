import json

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


def test_serialize_trip_event_is_compact_json_utf8() -> None:
    payload = serialize_trip_event({"trip_id": "1-0", "fare_amount": 9.0, "pickup_datetime": "x"})
    data = json.loads(payload.decode("utf-8"))
    assert data["trip_id"] == "1-0"
    assert " " not in payload.decode("utf-8")