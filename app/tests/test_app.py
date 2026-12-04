from types import SimpleNamespace
from unittest.mock import Mock

from fastapi.testclient import TestClient

from assessment_service import __main__ as cli
from assessment_service.main import app

client = TestClient(app)


def test_root_returns_service_details() -> None:
    response = client.get("/")

    assert response.status_code == 200
    assert response.json() == {
        "message": "Hello from DevOps Task!",
        "status": "running",
        "version": "0.1.1",
    }


def test_health_returns_healthy() -> None:
    response = client.get("/health")

    assert response.status_code == 200
    assert response.json() == {"status": "healthy"}


def test_metrics_exposes_prometheus_metrics() -> None:
    client.get("/")
    response = client.get("/metrics")

    assert response.status_code == 200
    assert "http_requests_total" in response.text
    assert "http_request_duration_seconds" in response.text


def test_main_starts_uvicorn_with_configured_settings(monkeypatch) -> None:
    settings = SimpleNamespace(port=8090, log_level="DEBUG")
    run_mock = Mock()

    monkeypatch.setattr(cli, "get_settings", lambda: settings)
    monkeypatch.setattr(cli.uvicorn, "run", run_mock)

    cli.main()

    run_mock.assert_called_once_with(
        "assessment_service.main:app",
        host="0.0.0.0",
        port=8090,
        log_level="debug",
    )
