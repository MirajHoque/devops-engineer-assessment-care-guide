# DevOps Engineer Assessment - Care Guide

A small web service using Python FastAPI.

## Step 1: Application & Containerization

### Prerequisites

- Python 3.12 or later
- [uv](https://docs.astral.sh/uv/)
- Docker Engine or Docker Desktop with Docker Compose

### Application

The FastAPI service provides:

| Endpoint | Purpose |
| --- | --- |
| `GET /` | Returns the service message, status, and version |
| `GET /health` | Liveness/readiness health check |
| `GET /metrics` | Prometheus metrics, including request counts, errors, and latency |

The application reads `APP_PORT`, `APP_LOG_LEVEL`, and `APP_ENVIRONMENT` from environment variables. Defaults are port `8000`, log level `INFO`, and environment `development`. The example values are in `app/.env.example`; do not commit a real `.env` file.

Application lifecycle and request logs are emitted as JSON to stdout. Uvicorn also emits its own server logs.

### Run tests

From the repository root:

```bash
cd app
uv sync
uv run pytest
```

### Build and run with Docker Compose

From the repository root:

```bash
docker compose up --build -d
docker compose ps
```

The service is available at:

- <http://localhost:8080/> — service response
- <http://localhost:8080/health> — health check
- <http://localhost:8080/metrics> — Prometheus metrics

To view application logs:

```bash
docker compose logs app
```

To stop the service:

```bash
docker compose down
```

Compose configures a health check, restart policy, and CPU and memory limits for the service.

### Container image

The image is built from a pinned Python Alpine base image using a multi-stage Dockerfile. The runtime image runs the application as a non-root user and includes an image health check and OCI metadata labels.

Image: `devops-assessment-service:0.1.0`

Docker Desktop reported **118 MB disk usage** and **28.5 MB content size** for this local image. These are different measurements and can vary by Docker version, platform, and shared image layers.