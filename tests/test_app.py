import pytest
from fastapi.testclient import TestClient

from highscore.main import create_app


@pytest.fixture
def client(tmp_path):
    return TestClient(create_app(str(tmp_path / "scores.db")))


def test_scores_are_listed_best_first(client):
    for name, score in [("ann", 5), ("bo", 50)]:
        assert client.post("/api/scores", json={"name": name, "score": score}).status_code == 201
    assert [row["name"] for row in client.get("/api/scores").json()] == ["bo", "ann"]


@pytest.mark.parametrize(
    "body",
    [
        {"name": "  ", "score": 1},
        {"name": "x" * 21, "score": 1},
        {"name": "a", "score": -1},
        {"name": "a", "score": 201},
        {"name": "a", "score": "7"},
    ],
)
def test_bad_entries_are_rejected(client, body):
    assert client.post("/api/scores", json=body).status_code == 422


def test_frontend_is_served(client):
    assert "Click Sprint" in client.get("/").text
