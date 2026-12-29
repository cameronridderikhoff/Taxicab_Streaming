"""Replay taxi CSV rows to IoT Hub with tunable throughput knobs."""

from __future__ import annotations

import asyncio
import csv
import logging
import time
from collections.abc import AsyncIterator, Iterator
from typing import TYPE_CHECKING, Any

from taxicab_simulator.config import SimulatorConfig

if TYPE_CHECKING:
    from azure.iot.device import IoTHubDeviceClient
from taxicab_simulator.events import row_to_trip_event, serialize_trip_event

logger = logging.getLogger(__name__)


def iter_csv_rows(
    path: str, max_rows: int | None
) -> Iterator[tuple[int, dict[str, Any]]]:
    with open(path, newline="", encoding="utf-8") as handle:
        reader = csv.DictReader(handle)
        for index, row in enumerate(reader):
            if max_rows is not None and index >= max_rows:
                break
            yield index, row


async def row_stream(
    config: SimulatorConfig,
) -> AsyncIterator[tuple[int, dict[str, Any]]]:
    """Cycle CSV rows when loop_forever is enabled."""
    while True:
        for item in iter_csv_rows(config.csv_path, config.max_rows):
            yield item
        if not config.loop_forever:
            return


class TripSimulator:
    def __init__(self, config: SimulatorConfig) -> None:
        from azure.iot.device import IoTHubDeviceClient

        self._config = config
        self._client = IoTHubDeviceClient.create_from_connection_string(
            config.connection_string
        )
        self._sent = 0

    async def run(self) -> None:
        logger.info(
            "Starting simulator rate=%s batch=%s concurrency=%s csv=%s",
            self._config.rate_per_second,
            self._config.batch_size,
            self._config.concurrency,
            self._config.csv_path,
        )
        self._client.connect()
        try:
            queue: asyncio.Queue[tuple[int, dict[str, Any]] | None] = asyncio.Queue(
                maxsize=self._config.concurrency * self._config.batch_size * 2
            )
            producers = [asyncio.create_task(self._fill_queue(queue)) for _ in range(1)]
            workers = [
                asyncio.create_task(self._worker(queue))
                for _ in range(self._config.concurrency)
            ]
            await asyncio.gather(*producers)
            for _ in workers:
                await queue.put(None)
            await asyncio.gather(*workers)
        finally:
            self._client.shutdown()
        logger.info("Simulator finished; messages sent=%s", self._sent)

    async def _fill_queue(
        self, queue: asyncio.Queue[tuple[int, dict[str, Any]] | None]
    ) -> None:
        async for item in row_stream(self._config):
            await queue.put(item)

    async def _worker(
        self, queue: asyncio.Queue[tuple[int, dict[str, Any]] | None]
    ) -> None:
        # Target aggregate rate across all workers and batch sends.
        interval = (self._config.batch_size * self._config.concurrency) / max(
            self._config.rate_per_second, 0.001
        )
        while True:
            batch: list[tuple[int, dict[str, Any]]] = []
            for _ in range(self._config.batch_size):
                item = await queue.get()
                if item is None:
                    if batch:
                        await self._send_batch(batch)
                    queue.task_done()
                    return
                batch.append(item)
                queue.task_done()

            await self._send_batch(batch)
            await asyncio.sleep(interval)

    async def _send_batch(self, batch: list[tuple[int, dict[str, Any]]]) -> None:
        for row_index, row in batch:
            event = row_to_trip_event(row, row_index)
            payload = serialize_trip_event(event)
            # Device SDK is sync; offload to thread to allow concurrency.
            await asyncio.to_thread(self._client.send_message, payload)
            self._sent += 1
            if self._sent % 500 == 0:
                logger.info("sent=%s", self._sent)


async def run_simulator(config: SimulatorConfig) -> None:
    simulator = TripSimulator(config)
    await simulator.run()


def main() -> None:
    logging.basicConfig(
        level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s"
    )
    config = SimulatorConfig.from_env()
    asyncio.run(run_simulator(config))


if __name__ == "__main__":
    main()
