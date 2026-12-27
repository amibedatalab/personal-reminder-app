import secrets

import jwt
import pytest
from fastapi.testclient import TestClient
from app.main import create_app
from app.config import database_url


def test_config(monkeypatch):
    monkeypatch.setenv("DB_PASSWORD_FILE", "")
    monkeypatch.setenv("DB_PASSWORD", "")
    with pytest.raises(RuntimeError):
        database_url()
    monkeypatch.setenv("DB_PASSWORD", "example:@/#%")
    assert database_url().password == "example:@/#%"


def test_accounts():
    # Never use deployment credentials for tests.
    import os
    assert os.environ.get("DB_HOST") == "127.0.0.1" and os.environ.get("DB_NAME") == "roomi_test"
    key = os.environ["JWT_SECRET"]
    with TestClient(create_app()) as client:
        assert client.get("/healthz").json() == {"status": "ok"}
        assert client.get("/readyz").json() == {"status": "ready"}
        body = {"email": secrets.token_hex(8) + "@example.com", "password": secrets.token_urlsafe(24)}
        assert client.get("/v1/me").status_code == 401
        assert client.post("/v1/auth/signup", json=body).status_code == 422
        signup = dict(body, full_name="  Test Person  ")
        invalid = client.post("/v1/auth/signup", json={**signup, "password": "short"})
        assert invalid.status_code == 422 and "short" not in invalid.text
        created = client.post("/v1/auth/signup", json=signup)
        assert created.status_code == 201 and created.json()["access_token"]
        assert client.post("/v1/auth/signup", json=signup).status_code == 409
        assert client.post("/v1/auth/login", json={**body, "password": secrets.token_urlsafe()}).status_code == 401
        tokens = client.post("/v1/auth/login", json={**body,"email": body["email"].upper()}).json()
        refresh = {"refresh_token": tokens["refresh_token"]}
        new = client.post("/v1/auth/refresh", json=refresh).json()
        assert client.post("/v1/auth/refresh", json=refresh).status_code == 401
        token = new["access_token"]
        headers = {"Authorization": "Bearer " + token}
        profile = client.get("/v1/me", headers=headers)
        assert profile.json() == {"id": tokens["account_id"], "email": body["email"], "full_name":"Test Person"}
        claims = jwt.decode(token, key, algorithms=["HS256"], audience="roomi-mobile")
        expired = jwt.encode({**claims, "exp": 1}, key, algorithm="HS256")
        for bad in (expired, "invalid"):
            assert client.get("/v1/me", headers={"Authorization": "Bearer " + bad}).status_code == 401
        assert client.post("/v1/auth/logout", headers=headers).status_code == 204
        assert client.get("/v1/me", headers=headers).status_code == 401
        assert client.post("/v1/auth/refresh", json={"refresh_token":new["refresh_token"]}).status_code == 401
