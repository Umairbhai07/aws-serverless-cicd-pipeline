import pytest

from app.main import create_app


@pytest.fixture()
def client(monkeypatch):
    monkeypatch.setenv("APP_VERSION", "1.2.3")
    monkeypatch.setenv("APP_ENV", "test")
    app = create_app()
    app.config.update(TESTING=True)
    return app.test_client()


def test_index_returns_service_metadata(client):
    response = client.get("/")
    assert response.status_code == 200
    body = response.get_json()
    assert body["service"] == "pulse-api"
    assert body["version"] == "1.2.3"
    assert body["environment"] == "test"


def test_health_is_ok(client):
    response = client.get("/health")
    assert response.status_code == 200
    assert response.get_json() == {"status": "ok"}


def test_version_reports_uptime(client):
    body = client.get("/version").get_json()
    assert body["version"] == "1.2.3"
    assert body["uptime_seconds"] >= 0


def test_unknown_path_is_json_404(client):
    response = client.get("/does-not-exist")
    assert response.status_code == 404
    assert response.get_json() == {"error": "not found"}
