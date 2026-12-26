import os
from pathlib import Path

from dotenv import load_dotenv
from sqlalchemy import URL

ROOT = Path(__file__).resolve().parents[1]


def setting(name: str) -> str:
    path = os.getenv(name + "_FILE")
    if path:
        return Path(path).read_text(encoding="utf8").rstrip("\r\n")
    return os.environ.get(name, "")


def database_url():
    load_dotenv(ROOT / ".env", interpolate=False)
    required = ("DB_HOST", "DB_NAME", "DB_USER", "DB_PASSWORD")
    missing = [name for name in required if not setting(name)]
    if missing:
        raise RuntimeError("Missing backend configuration: " + ", ".join(missing))
    host = setting("DB_HOST")
    mode = setting("DB_SSL_MODE") or "verify-full"
    if host not in ("localhost", "127.0.0.1", "::1") and mode != "verify-full":
        raise RuntimeError("Remote PostgreSQL connections require verify-full")
    query = {"sslmode": mode, "connect_timeout": "8"}
    if mode == "verify-full":
        cert = setting("DB_SSL_ROOT_CERT")
        if cert:
            query["sslrootcert"] = str(ROOT / cert)
    return URL.create("postgresql+psycopg", username=setting("DB_USER"),
                      password=setting("DB_PASSWORD"), host=host,
                      port=int(setting("DB_PORT") or "5432"),
                      database=setting("DB_NAME"), query=query)


def settings():
    url = database_url()
    key = setting("JWT_SECRET")
    if len(key.encode()) < 32:
        raise RuntimeError("Supply a random JWT_SECRET of at least 32 bytes")
    return url, key
