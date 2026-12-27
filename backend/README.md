# Roomi accounts

FastAPI uses SQLAlchemy, Psycopg 3 and PostgreSQL. Alembic owns two tables in the roomi_private schema, accounts and sessions. Keep this schema outside Supabase's exposed schemas. Roomi uses its own JWT issuer, separate from Supabase Auth. No device tasks, images or reminders are sent to the server.

## Docker

Run these commands from the repository root. Docker packages the API only. PostgreSQL stays on Supabase and Flutter runs on the phone.

1. Start Docker Desktop with Linux containers.
2. Keep your existing `backend/.env`. For a fresh checkout, copy `backend/.env.example` to `backend/.env`, configure the database password and generate an independent random JWT secret of at least 32 bytes.
3. Place the Supabase CA at `backend/secrets/prod-ca-2021.crt`. If the file lives elsewhere, set `$env:ROOMI_CA_PATH` to its host path before running Compose. Compose mounts this file and the configuration read-only.
4. Choose either plain Docker or Compose below. The configured Supabase direct endpoint needs outbound IPv6. Both examples enable IPv6 on the container network. The host must also have IPv6 connectivity.

### Plain Docker (PowerShell)

Run the network creation command once per Docker host. If the container already exists, use `docker start roomi-api` to restart it. Recreate it after changing the image or mount settings.

```powershell
docker build -t roomi-api:local .
docker network create --ipv6 roomi-dualstack
docker run -d --name roomi-api --network roomi-dualstack `
  -p 127.0.0.1:8080:8080 -e PORT=8080 `
  --mount "type=bind,source=$PWD/backend/.env,target=/srv/roomi/.env,readonly" `
  --mount "type=bind,source=$PWD/backend/secrets/prod-ca-2021.crt,target=/run/secrets/roomi-ca.crt,readonly" `
  -e DB_SSL_ROOT_CERT=/run/secrets/roomi-ca.crt roomi-api:local
Invoke-RestMethod http://127.0.0.1:8080/readyz
docker logs roomi-api
```

Open [Swagger](http://127.0.0.1:8080/docs). For USB debugging run `adb reverse tcp:8000 tcp:8080`. Use `docker stop roomi-api` to stop it.

### Docker Compose

Stop any local Uvicorn server already listening on port 8000, or set `$env:ROOMI_HOST_PORT = "8001"` before starting Compose.

```powershell
docker compose build api
docker compose up -d --wait
docker compose ps
Invoke-RestMethod http://127.0.0.1:8000/healthz
docker compose logs -f api
```

Use the selected port for the health check and [interactive API docs](http://127.0.0.1:8000/docs). With USB testing on an alternate port, use `adb reverse tcp:8000 tcp:8001`. To stop the container run `docker compose down`. After editing .env, use `docker compose up -d --force-recreate --wait`.

### Database migrations

Run `docker compose run --rm api alembic heads` to inspect the packaged revision without connecting. For a new database or pending migrations, verify the database target, then run `docker compose run --rm api alembic upgrade head` once before starting the new version. API startup never runs migrations.

### Cloud image

Use the same image on a cloud runtime with outbound IPv6, or configure the Supabase session pooler for IPv4-only networks. Check `/readyz` for database readiness (HTTP 503 if unavailable). The default image command starts the API without migrations. For a release job, use `alembic upgrade head` as the container command with the same runtime configuration.

Leave the service root directory blank. Use `.` as the build context and `./Dockerfile` as the Dockerfile path. From the repository root, build with `docker build -t roomi-api .`. Leave the default start command in place. It listens on the platform's PORT or 8000. The HTTP liveness endpoint is `/healthz`. It checks the API process only.

Inject DB_HOST, DB_PORT, DB_NAME, DB_USER, DB_PASSWORD, DB_SSL_MODE=verify-full, DB_SSL_ROOT_CERT and JWT_SECRET at runtime through the hosting provider. Mount the CA certificate as a file and use its absolute container path in DB_SSL_ROOT_CERT. Do not upload .env with the source or set credentials as build arguments. The image runs as UID 10001, which needs read access to mounted files. Use HTTPS at the ingress, configure rate limits, and use a one-off migration job with appropriate permissions. Set the app's ROOMI_API_URL to the HTTPS origin when building the mobile release.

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

Debug builds default to localhost through the USB tunnel. For an emulator without the tunnel, use `flutter run --dart-define=ROOMI_API_URL=http://10.0.2.2:8000`. Release builds default to `https://personal-reminder-app-jxin.onrender.com`. Override it with `flutter build apk --release --dart-define=ROOMI_API_URL=https://api.example.com`. Verify that `/readyz` reports ready before testing authentication. Never put the PostgreSQL hostname, credentials or JWT secret in the client.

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
