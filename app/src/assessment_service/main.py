import logging
import time
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request
from fastapi.responses import Response
from prometheus_client import CONTENT_TYPE_LATEST, generate_latest

from assessment_service.config import get_settings
from assessment_service.logging_config import configure_logging
from assessment_service.metrics import ERROR_COUNT, REQUEST_COUNT, REQUEST_LATENCY

settings = get_settings()
configure_logging(settings.log_level)
logger = logging.getLogger(__name__)


@asynccontextmanager
async def lifespan(_: FastAPI) -> AsyncIterator[None]:
    logger.info("service_starting", extra={"environment": settings.environment})
    try:
        yield
    finally:
        logger.info("service_stopping", extra={"environment": settings.environment})


app = FastAPI(
    title="DevOps Assessment - small web service",
    lifespan=lifespan,
)

APP_VERSION = "0.1.0"


@app.middleware("http")
async def record_request_metrics(request: Request, call_next):
    start_time = time.perf_counter()
    status_code = 500

    try:
        response = await call_next(request)
        status_code = response.status_code
        return response
    finally:
        route = request.scope.get("route")
        path = getattr(route, "path", "unmatched")
        method = request.method
        duration = time.perf_counter() - start_time

        logger.info(
            "http_request",
            extra={
                "environment": settings.environment,
                "method": method,
                "path": path,
                "status_code": status_code,
                "duration_seconds": duration,
            },
        )

        REQUEST_COUNT.labels(
            method=method,
            path=path,
            status=str(status_code),
        ).inc()

        if status_code >= 400:
            ERROR_COUNT.labels(method=method, path=path).inc()

        REQUEST_LATENCY.labels(method=method, path=path).observe(duration)


@app.get("/")
def read_root() -> dict[str, str]:
    return {
        "message": "Hello from DevOps Task!",
        "status": "running",
        "version": APP_VERSION,
    }


@app.get("/health")
def health_check() -> dict[str, str]:
    return {"status": "healthy"}


@app.get("/metrics", include_in_schema=False)
def metrics() -> Response:
    return Response(
        content=generate_latest(),
        media_type=CONTENT_TYPE_LATEST,
    )
