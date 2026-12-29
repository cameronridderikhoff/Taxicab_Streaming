from __future__ import annotations

import asyncio
from pathlib import Path

from taxicab_simulator.config import SimulatorConfig
from taxicab_simulator.producer import iter_csv_rows, row_stream

FIXTURE_CSV = (
    Path(__file__).resolve().parent.parent / "fixtures" / "yellow_tripdata_sample.csv"
)


def _config(
    *,
    loop_forever: bool = False,
    max_rows: int | None = None,
    csv_path: str | None = None,
) -> SimulatorConfig:
    return SimulatorConfig(
        connection_string="HostName=x.azure-devices.net;DeviceId=d;SharedAccessKey=k",
        csv_path=csv_path or str(FIXTURE_CSV),
        rate_per_second=10.0,
        batch_size=1,
        concurrency=1,
        max_rows=max_rows,
        loop_forever=loop_forever,
    )


def test_iter_csv_rows_yields_indexed_dicts_from_fixture() -> None:
    rows = list(iter_csv_rows(str(FIXTURE_CSV), max_rows=None))
    assert len(rows) == 4
    index, first = rows[0]
    assert index == 0
    assert first["VendorID"] == "2"
    assert "fare_amount" in first


def test_iter_csv_rows_respects_max_rows() -> None:
    rows = list(iter_csv_rows(str(FIXTURE_CSV), max_rows=2))
    assert len(rows) == 2
    assert rows[-1][0] == 1


async def _collect_row_indices(
    config: SimulatorConfig, limit: int | None = None
) -> list[int]:
    collected: list[int] = []
    async for index, _row in row_stream(config):
        collected.append(index)
        if limit is not None and len(collected) >= limit:
            break
    return collected


def test_row_stream_stops_after_one_pass_when_not_looping() -> None:
    config = _config(loop_forever=False, max_rows=1)
    collected = asyncio.run(_collect_row_indices(config))
    assert collected == [0]


def test_row_stream_cycles_when_loop_forever() -> None:
    config = _config(loop_forever=True, max_rows=1)
    collected = asyncio.run(_collect_row_indices(config, limit=3))
    assert collected == [0, 0, 0]
