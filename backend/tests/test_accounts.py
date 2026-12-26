import secrets
import jwt
import pytest
from fastapi.testclient import TestClient
from app.main import create_app


def test_accounts(tmp_path, monkeypatch):
    key = secrets.token_urlsafe(48)
    monkeypatch.setenv("DATABASE_URL", "sqlite:///" + (tmp_path / "test.db").as_posix())
    monkeypatch.setenv("DATABASE_URL_FILE", "")
    monkeypatch.setenv("JWT_SECRET_FILE", "")
    monkeypatch.setenv("JWT_SECRET", "")
    with pytest.raises(RuntimeError):
        create_app()
    signing = tmp_path / "key"
    signing.write_text(key)
    monkeypatch.setenv("JWT_SECRET_FILE", str(signing))
    with TestClient(create_app()) as client:
        body = {"username": "sample", "password": secrets.token_urlsafe(24)}
        assert client.get("/v1/me").status_code == 401
        invalid = client.post("/v1/auth/register", json={**body, "password": "short"})
        assert invalid.status_code == 422 and "short" not in invalid.text
        assert client.post("/v1/auth/register", json=body).status_code == 201
        assert client.post("/v1/auth/register", json=body).status_code == 409
        assert client.post("/v1/auth/login", json={**body, "password": secrets.token_urlsafe()}).status_code == 401
        token = client.post("/v1/auth/login", json=body).json()["access_token"]
        headers = {"Authorization": "Bearer " + token}
        profile = client.get("/v1/me", headers=headers)
        assert profile.status_code == 200 and set(profile.json()) == {"username", "id"}
        claims = jwt.decode(token, key, algorithms=["HS256"], audience="roomi-mobile")
        expired = jwt.encode({**claims, "exp": 1}, key, algorithm="HS256")
        for bad in (expired, "invalid"):
            assert client.get("/v1/me", headers={"Authorization": "Bearer " + bad}).status_code == 401
        assert client.post("/v1/auth/logout", headers=headers).status_code == 204
        assert client.get("/v1/me", headers=headers).status_code == 401
