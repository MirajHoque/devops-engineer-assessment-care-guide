#!/usr/bin/env bash
# ==============================================================================
# Author:      Ashraful Hoque Miraj
# Date:        2026-12-04
# Description: Deploys a Docker container image from AWS ECR, polls the local
#              /health endpoint, and rolls back to the prior container image if
#              the health check fails.
# ==============================================================================
set -Eeuo pipefail

: "${APP_IMAGE:?APP_IMAGE must be set}"
: "${AWS_REGION:?AWS_REGION must be set}"
: "${CONTAINER_NAME:?CONTAINER_NAME must be set}"
: "${APP_PORT:?APP_PORT must be set}"
: "${APP_ENVIRONMENT:?APP_ENVIRONMENT must be set}"
: "${LOG_GROUP:?LOG_GROUP must be set}"

registry="${APP_IMAGE%%/*}"
previous_image="$(docker inspect --format='{{.Config.Image}}' "$CONTAINER_NAME" 2>/dev/null || true)"

aws ecr get-login-password --region "$AWS_REGION" \
  | docker login --username AWS --password-stdin "$registry"

docker pull "$APP_IMAGE"

run_container() {
  docker run --detach \
    --name "$CONTAINER_NAME" \
    --restart unless-stopped \
    --publish "${APP_PORT}:${APP_PORT}" \
    --env "APP_PORT=${APP_PORT}" \
    --env "APP_LOG_LEVEL=INFO" \
    --env "APP_ENVIRONMENT=${APP_ENVIRONMENT}" \
    --log-driver=awslogs \
    --log-opt "awslogs-region=${AWS_REGION}" \
    --log-opt "awslogs-group=${LOG_GROUP}" \
    --log-opt "awslogs-stream=${CONTAINER_NAME}" \
    --log-opt "awslogs-create-group=false" \
    --log-opt "mode=non-blocking" \
    --log-opt "max-buffer-size=4m" \
    "$1"
}

wait_for_health() {
  for _ in {1..30}; do
    if curl --fail --silent "http://127.0.0.1:${APP_PORT}/health"; then
      printf '\n'
      return 0
    fi
    sleep 2
  done

  return 1
}

rollback() {
  echo "Deployment health check failed; restoring previous image."
  docker rm --force "$CONTAINER_NAME" >/dev/null 2>&1 || true

  if [[ -z "$previous_image" ]]; then
    echo "No previous image is available to restore."
    return 1
  fi

  run_container "$previous_image"
  wait_for_health
}

docker rm --force "$CONTAINER_NAME" >/dev/null 2>&1 || true

if ! run_container "$APP_IMAGE"; then
  rollback
  exit 1
fi

if wait_for_health; then
  echo "Deployment healthy: $APP_IMAGE"
  exit 0
fi

rollback
exit 1