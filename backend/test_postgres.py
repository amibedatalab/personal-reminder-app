"""Run migrations and API tests on a disposable loopback-only PostgreSQL cluster."""
import os
from pathlib import Path
import secrets
import socket
import shutil
import time
import subprocess
import sys
import tempfile

if __name__ == "__main__":
    os.chdir(Path(__file__).resolve().parent)
    with tempfile.TemporaryDirectory(prefix="roomi-pg-") as tmp:
        root = Path(tmp)
        data = root / "cluster"
        pw = root / "password"
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            port = str(sock.getsockname()[1])
        password = secrets.token_urlsafe(40)
        pw.write_text(password, encoding="ascii")
        env = {**os.environ, "DB_HOST":"127.0.0.1", "DB_NAME":"roomi_test", "DB_USER":"postgres",
               "DB_PASSWORD":password, "DB_PORT":port, "DB_SSL_MODE":"disable",
               "JWT_SECRET":secrets.token_urlsafe(40), "PGPASSWORD":password, "PYTHON_DOTENV_DISABLED":"1"}
        for name in list(env):
            if name.startswith(("DB_", "JWT_")) and name.endswith("_FILE"):
                del env[name]
        def run(*args):
            subprocess.run(args, check=True, env=env)
        run("initdb", "-D", data, "-U", "postgres", "-A", "scram-sha-256",
            "--pwfile", pw, "--encoding=UTF8", "--locale=C")
        run("pg_ctl", "-D", data, "-l", root/"server.log", "-o", f"-p {port} -h 127.0.0.1", "-w", "start")
        try:
            run("createdb", "-h", "127.0.0.1", "-p", port, "-U", "postgres", "roomi_test")
            for action in [("upgrade","head"), ("check",), ("downgrade","base"), ("upgrade","head")]:
                run(sys.executable, "-m", "alembic", *action)
            run(sys.executable, "-m", "pytest", "-q", "--tb=short", "tests")
            if "--flutter" in sys.argv:
                with socket.socket() as http:
                    http.bind(("127.0.0.1", 0))
                    api_port = http.getsockname()[1]
                server = subprocess.Popen([sys.executable, "-m", "uvicorn", "app.main:create_app",
                                           "--factory", "--port", str(api_port)], env=env)
                try:
                    for attempt in range(100):
                        try:
                            socket.create_connection(("127.0.0.1", api_port), timeout=1).close()
                            break
                        except OSError:
                            time.sleep(0.1)
                    else:
                        raise RuntimeError("Test API startup failed")
                    subprocess.run([shutil.which("flutter"), "test", "--no-pub",
                                    "--dart-define=ROOMI_LOCAL_TEST=true",
                                    f"--dart-define=ROOMI_API_URL=http://127.0.0.1:{api_port}",
                                    "test/auth_api_test.dart"], cwd="..", check=True)
                finally:
                    server.terminate()
                    server.wait(timeout=10)
        finally:
            run("pg_ctl", "-D", data, "-m", "fast", "-w", "stop")
