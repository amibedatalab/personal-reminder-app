# Roomi accounts

FastAPI uses SQLAlchemy, Psycopg 3 and PostgreSQL. Alembic owns two tables in the roomi_private schema, accounts and sessions. Keep this schema outside Supabase's exposed schemas. Roomi uses its own JWT issuer, separate from Supabase Auth. No device tasks, images or reminders are sent to the server.

## First run in PowerShell

Start in the repository root. Skip virtual environment creation if it already exists.

```powershell
Set-Location backend
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe init_local.py
```

The initializer fills missing fields from .env.example, generates a random JWT_SECRET if blank and preserves an existing key. Edit backend/.env on the server only. Use the Supabase database password in DB_PASSWORD, not the API key. Single-quote values containing spaces or #. The driver receives the raw password, with no URL encoding. Download the database SSL root certificate from the Supabase dashboard and set DB_SSL_ROOT_CERT to its actual path relative to backend or an absolute path. The default path is secrets/prod-ca-2021.crt. Never commit .env or keys.

DB_SSL_MODE defaults to verify-full. If the direct connection requires IPv6 and the host lacks it, use the session pooler host, port and username from the Supabase Connect dialog and its appropriate CA. Production should use a least-privilege runtime database account and a separate migration account. DB_PASSWORD_FILE and JWT_SECRET_FILE support mounted secrets. Environment settings override .env.

## Migrate and run

After checking the target database, from backend run

```powershell
.\.venv\Scripts\python.exe -m alembic upgrade head
.\.venv\Scripts\python.exe -m alembic current
.\.venv\Scripts\python.exe -m uvicorn app.main:create_app --factory --host 127.0.0.1 --port 8000
```

Open [local API docs](http://127.0.0.1:8000/docs). An existing SQLite demo database stays untouched. There is no automatic migration of test accounts.

## Android

With USB debugging enabled and the device connected, run in a second PowerShell window from the repository root

```powershell
adb reverse tcp:8000 tcp:8000
flutter run
```

Debug builds default to localhost through the USB tunnel. For an emulator without the tunnel, use `flutter run --dart-define=ROOMI_API_URL=http://10.0.2.2:8000`. Release builds require an HTTPS API origin supplied at build time, for example `flutter build apk --release --dart-define=ROOMI_API_URL=https://api.example.com`. Replace the example with the deployed FastAPI origin. Never put the PostgreSQL hostname, credentials or JWT secret in the client.

The app keeps credentials for the session in platform secure storage and does not retain the password. It refreshes expired access tokens at startup. Offline startup can reopen a cached local workspace for up to 30 days. Offline logout clears device tokens but cannot revoke the remote session. Logout pauses local alarms. Local data is partitioned by account ID. Legacy demo data remains separate and is not automatically assigned to a new user.

## Routes

| Method | Route | Request |
|---|---|---|
| POST | /v1/auth/signup | full_name, email, password (12–256 characters) |
| POST | /v1/auth/login | email, password |
| POST | /v1/auth/refresh | refresh_token |
| GET | /v1/me | Bearer access JWT |
| POST | /v1/auth/logout | Bearer access JWT |

Signup and login return a 15-minute JWT and a single-use rotating refresh token with a 30-day session limit. Only a digest of the refresh token is stored. Logout revokes that session. Passwords are hashed with Argon2. Email verification, password recovery and production throttling have not been implemented. Keep the API local until appropriate deployment controls are in place.

## Test

With PostgreSQL tools on PATH, run `.\.venv\Scripts\python.exe test_postgres.py` from backend. It creates a disposable loopback database, tests migrations in both directions and exercises the API without using your Supabase credentials. Add `--flutter` to run the Flutter authentication client against a live temporary API with mock device token storage.
