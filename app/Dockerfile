# syntax=docker/dockerfile:1

FROM python:3.12.12-alpine3.22 AS builder

WORKDIR /app

RUN python -m pip install --no-cache-dir uv==0.8.15

COPY pyproject.toml uv.lock ./
RUN uv sync --locked --no-dev --no-install-project

FROM python:3.12.12-alpine3.22 AS runtime
RUN apk upgrade --no-cache

ARG APP_VERSION=0.1.0

LABEL org.opencontainers.image.title="DevOps Assessment Service" \
      org.opencontainers.image.description="Small web service for the DevOps assessment" \
      org.opencontainers.image.version="${APP_VERSION}"

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PYTHONPATH=/app/src \
    PATH="/app/.venv/bin:$PATH" \
    APP_PORT=8000 \
    APP_LOG_LEVEL=INFO \
    APP_ENVIRONMENT=production

WORKDIR /app

RUN addgroup -S -g 10001 app \
    && adduser -S -D -H -u 10001 -G app app

COPY --from=builder /app/.venv /app/.venv
COPY src/ /app/src/

USER 10001:10001

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD ["python", "-c", "import os, urllib.request; urllib.request.urlopen('http://127.0.0.1:' + os.getenv('APP_PORT', '8000') + '/health', timeout=2)"]

CMD ["python", "-m", "assessment_service"]