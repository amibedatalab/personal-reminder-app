import os
from pathlib import Path
from dotenv import load_dotenv


def setting(name: str) -> str:
    path = os.getenv(name + "_FILE")
    if path:
        return Path(path).read_text(encoding="utf8").strip()
    return os.environ.get(name, "").strip()


def settings():
    load_dotenv(Path(__file__).resolve().parents[1] / ".env", interpolate=False)
    key = setting("JWT_SECRET")
    url = setting("DATABASE_URL")
    if len(key.encode()) < 32 or not url:
        raise RuntimeError("Supply DATABASE_URL and a random JWT_SECRET of at least 32 bytes")
    return url, key
