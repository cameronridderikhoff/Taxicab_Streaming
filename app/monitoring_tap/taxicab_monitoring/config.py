from __future__ import annotations

import os
from dataclasses import dataclass


@dataclass(frozen=True)
class MonitoringTapConfig:
    connection_string: str
    topic_name: str
    subscription_name: str
    prefetch_count: int
    max_wait_seconds: int

    @staticmethod
    def from_env() -> MonitoringTapConfig:
        connection = os.environ.get("SERVICEBUS_CONNECTION_STRING", "").strip()
        if not connection:
            raise ValueError("SERVICEBUS_CONNECTION_STRING is required")
        return MonitoringTapConfig(
            connection_string=connection,
            topic_name=os.environ.get("SERVICEBUS_TOPIC_NAME", "taxi-trips"),
            subscription_name=os.environ.get(
                "SERVICEBUS_SUBSCRIPTION_NAME", "monitoring-tap"
            ),
            prefetch_count=int(os.environ.get("SERVICEBUS_PREFETCH_COUNT", "0")),
            max_wait_seconds=int(os.environ.get("SERVICEBUS_MAX_WAIT_SECONDS", "30")),
        )
