"""Create an untracked development configuration once, without printing credentials."""
from pathlib import Path
import secrets

if __name__ == "__main__":
    target = Path(__file__).with_name(".env")
    if target.exists():
        raise SystemExit("Existing .env left unchanged.")
    with target.open("x", encoding="utf8") as file:
        file.write("DATABASE_URL=sqlite:///roomi.sqlite\n")
        file.write("JWT_SECRET=" + secrets.token_urlsafe(48) + "\n")
