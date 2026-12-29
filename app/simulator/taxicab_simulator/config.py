"""Environment-driven configuration for the trip simulator."""

from __future__ import annotations

import os
from dataclasses import dataclass


@dataclass(frozen=True)
class SimulatorConfig:
    connection_string: str
    csv_path: str
    rate_per_second: float
    batch_size: int
    concurrency: int
    max_rows: int | None
    loop_forever: bool

    @staticmethod
    def from_env() -> SimulatorConfig:
        connection = os.environ.get("IOT_DEVICE_CONNECTION_STRING", "").strip()
        if not connection:
            raise ValueError("IOT_DEVICE_CONNECTION_STRING is required")

        rate = float(os.environ.get("SIMULATOR_RATE", "10"))
        batch_size = max(1, int(os.environ.get("SIMULATOR_BATCH_SIZE", "1")))
        concurrency = max(1, int(os.environ.get("SIMULATOR_CONCURRENCY", "1")))
        max_rows_raw = os.environ.get("SIMULATOR_MAX_ROWS", "").strip()
        max_rows = int(max_rows_raw) if max_rows_raw else None
        loop_forever = os.environ.get("SIMULATOR_LOOP", "true").lower() in (
            "1",
            "true",
            "yes",
        )

        csv_path = os.environ.get(
            "SIMULATOR_CSV_PATH",
            os.environ.get("DATA_CSV_PATH", "/data/yellow_tripdata_sample.csv"),
        )

        return SimulatorConfig(
            connection_string=connection,
            csv_path=csv_path,
            rate_per_second=rate,
            batch_size=batch_size,
            concurrency=concurrency,
            max_rows=max_rows,
            loop_forever=loop_forever,
        )
