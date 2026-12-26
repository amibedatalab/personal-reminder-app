# Roomi account API

This optional FastAPI service is separate from the offline mobile build. It stores a username, random account ID, Argon2 password hash and session version. It has no endpoints for audio, tickets, calendar data or tasks.

## Local development

Run these commands from the backend directory in PowerShell. Skip environment creation and initialization if already configured.

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe init_local.py
.\.venv\Scripts\python.exe -m pytest -q
.\.venv\Scripts\python.exe -m uvicorn app.main:create_app --factory --host 127.0.0.1
```

Open [local API docs](http://127.0.0.1:8000/docs). Register with a username of 3–64 letters, numbers, underscores, dots or hyphens and a password of 12–256 characters. Log in with the same JSON fields, then use the access token in Authorize.

| Method | Route | Access |
|---|---|---|
| POST | /v1/auth/register | Public |
| POST | /v1/auth/login | Public |
| GET | /v1/me | Bearer JWT |
| POST | /v1/auth/logout | Bearer JWT, invalidates all current sessions for the account |

Tokens expire after 15 minutes. Sign in again to obtain another token.

## Server configuration

For development, init_local.py creates a random signing key in ignored backend/.env. For deployment, inject DATABASE_URL and JWT_SECRET from a server secret manager, or provide DATABASE_URL_FILE and JWT_SECRET_FILE paths to mounted secrets. Files take precedence. Use an independent random key with at least 32 bytes for each environment. Keep these values out of Flutter, build arguments, logs and Git.

Only SQLite development tables are initialized automatically. Configure the selected database driver and schema migration before connecting an external database. Keep the service on loopback until HTTPS, login throttling and deployment secrets are configured.
