"""Initialize missing development settings without displaying or replacing secrets."""
from pathlib import Path
import secrets

if __name__ == "__main__":
    target = Path(__file__).with_name(".env")
    example = target.with_name(".env.example").read_text(encoding="utf8")
    current = target.read_text(encoding="utf8") if target.exists() else ""
    lines = [line for line in current.splitlines() if line != "DATABASE_URL=sqlite:///roomi.sqlite"]
    existing = {line.partition("=")[0] for line in lines}
    for line in example.splitlines():
        name = line.partition("=")[0]
        if not line.startswith("#") and name and name not in existing and name + "_FILE" not in existing:
            lines.append(line)
    lines = [line + secrets.token_urlsafe(48) if line == "JWT_SECRET=" else line for line in lines]
    target.write_text("\n".join(lines) + "\n", encoding="utf8")
