import pytest

from taxicab_simulator.config import SimulatorConfig


def _base_env(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv(
        "IOT_DEVICE_CONNECTION_STRING",
        "HostName=x.azure-devices.net;DeviceId=d;SharedAccessKey=k",
    )


def test_from_env_requires_connection_string(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("IOT_DEVICE_CONNECTION_STRING", raising=False)
    with pytest.raises(ValueError, match="IOT_DEVICE_CONNECTION_STRING"):
        SimulatorConfig.from_env()


def test_from_env_rejects_blank_connection_string(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setenv("IOT_DEVICE_CONNECTION_STRING", "   ")
    with pytest.raises(ValueError, match="IOT_DEVICE_CONNECTION_STRING"):
        SimulatorConfig.from_env()


def test_from_env_clamps_batch_and_concurrency_to_at_least_one(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    _base_env(monkeypatch)
    monkeypatch.setenv("SIMULATOR_BATCH_SIZE", "0")
    monkeypatch.setenv("SIMULATOR_CONCURRENCY", "-3")
    config = SimulatorConfig.from_env()
    assert config.batch_size == 1
    assert config.concurrency == 1


@pytest.mark.parametrize(
    ("loop_value", "expected"),
    [
        ("true", True),
        ("1", True),
        ("yes", True),
        ("false", False),
        ("0", False),
        ("no", False),
    ],
)
def test_from_env_parses_simulator_loop(
    monkeypatch: pytest.MonkeyPatch, loop_value: str, expected: bool
) -> None:
    _base_env(monkeypatch)
    monkeypatch.setenv("SIMULATOR_LOOP", loop_value)
    assert SimulatorConfig.from_env().loop_forever is expected


def test_from_env_max_rows_optional(monkeypatch: pytest.MonkeyPatch) -> None:
    _base_env(monkeypatch)
    monkeypatch.delenv("SIMULATOR_MAX_ROWS", raising=False)
    assert SimulatorConfig.from_env().max_rows is None

    monkeypatch.setenv("SIMULATOR_MAX_ROWS", "500")
    assert SimulatorConfig.from_env().max_rows == 500


def test_from_env_csv_path_prefers_simulator_over_data(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    _base_env(monkeypatch)
    monkeypatch.setenv("DATA_CSV_PATH", "/data/from-data.csv")
    monkeypatch.setenv("SIMULATOR_CSV_PATH", "/data/from-simulator.csv")
    assert SimulatorConfig.from_env().csv_path == "/data/from-simulator.csv"


def test_from_env_csv_path_falls_back_to_data_csv_path(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    _base_env(monkeypatch)
    monkeypatch.delenv("SIMULATOR_CSV_PATH", raising=False)
    monkeypatch.setenv("DATA_CSV_PATH", "/data/custom.csv")
    assert SimulatorConfig.from_env().csv_path == "/data/custom.csv"
