FROM python:3.12-slim-bookworm

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PORT=8000
WORKDIR /srv/roomi
COPY backend/requirements-runtime.txt ./
RUN python -m pip install --timeout 60 --retries 5 --no-cache-dir --disable-pip-version-check -r requirements-runtime.txt \
    && python -m pip check \
    && groupadd --gid 10001 roomi \
    && useradd --no-create-home --uid 10001 --gid 10001 roomi

COPY backend/app/*.py ./app/
COPY backend/migrations/env.py backend/migrations/script.py.mako ./migrations/
COPY backend/migrations/versions/*.py ./migrations/versions/
COPY backend/alembic.ini ./
USER 10001:10001
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD python -c "import os,urllib.request; urllib.request.urlopen('http://127.0.0.1:'+os.environ['PORT']+'/healthz',timeout=3).close()"
CMD ["sh", "-c", "exec python -m uvicorn app.main:create_app --factory --host 0.0.0.0 --port \"$PORT\""]
