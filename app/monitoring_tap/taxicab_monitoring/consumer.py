"""Receive taxi trip events from the monitoring-tap subscription and log throughput."""

from __future__ import annotations

import logging
import time

from azure.servicebus import ServiceBusClient, ServiceBusReceiveMode

from taxicab_monitoring.config import MonitoringTapConfig

logger = logging.getLogger(__name__)


def run_consumer(config: MonitoringTapConfig) -> None:
    logger.info(
        "Listening on topic=%s subscription=%s prefetch=%s",
        config.topic_name,
        config.subscription_name,
        config.prefetch_count,
    )
    received = 0
    start = time.monotonic()

    with ServiceBusClient.from_connection_string(config.connection_string) as client:
        receiver = client.get_subscription_receiver(
            topic_name=config.topic_name,
            subscription_name=config.subscription_name,
            receive_mode=ServiceBusReceiveMode.RECEIVE_AND_DELETE,
            prefetch_count=config.prefetch_count,
            max_wait_time=config.max_wait_seconds,
        )
        with receiver:
            for message in receiver:
                received += 1
                if received <= 5 or received % 100 == 0:
                    body = message.body
                    if isinstance(body, (list, tuple)):
                        body = b"".join(part for part in body)
                    logger.info("monitoring-tap message=%s body=%s", received, body)
                if received % 500 == 0:
                    elapsed = max(time.monotonic() - start, 0.001)
                    logger.info(
                        "monitoring-tap throughput=%.1f msg/s", received / elapsed
                    )


def main() -> None:
    logging.basicConfig(
        level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s"
    )
    run_consumer(MonitoringTapConfig.from_env())


if __name__ == "__main__":
    main()
