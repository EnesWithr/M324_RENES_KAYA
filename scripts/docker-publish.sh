#!/usr/bin/env bash
# Builds the m324-app image from Exercise2 and, on a push to main, pushes it to Docker Hub.
#
# Input (environment variables):
#   DOCKERHUB_USERNAME  Docker Hub user name (required)
#   DOCKERHUB_TOKEN     Docker Hub access token (required only when EVENT_NAME=push)
#   EVENT_NAME          GitHub event name, e.g. push or pull_request (required)
#   COMMIT_SHA          Full commit SHA, used as image tag (required)
set -euo pipefail

fail() {
  echo "ERROR: $*" >&2
  exit 1
}

for var in DOCKERHUB_USERNAME EVENT_NAME COMMIT_SHA; do
  if [[ -z "${!var:-}" ]]; then
    fail "required environment variable '$var' is missing or empty"
  fi
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$SCRIPT_DIR/../Exercise2"
IMAGE="$DOCKERHUB_USERNAME/m324-app"

echo "Building $IMAGE:latest and $IMAGE:$COMMIT_SHA from $APP_DIR"
docker build \
  --tag "$IMAGE:latest" \
  --tag "$IMAGE:$COMMIT_SHA" \
  "$APP_DIR"

if [[ "$EVENT_NAME" == "push" ]]; then
  if [[ -z "${DOCKERHUB_TOKEN:-}" ]]; then
    fail "required environment variable 'DOCKERHUB_TOKEN' is missing (needed to push)"
  fi

  echo "Logging in to Docker Hub as $DOCKERHUB_USERNAME"
  # --password-stdin: the token never appears in the process list or the shell history
  printf '%s' "$DOCKERHUB_TOKEN" | docker login --username "$DOCKERHUB_USERNAME" --password-stdin

  docker push "$IMAGE:latest"
  docker push "$IMAGE:$COMMIT_SHA"
  docker logout
  echo "Pushed $IMAGE:latest and $IMAGE:$COMMIT_SHA"
else
  echo "Event is '$EVENT_NAME': image built only, no login and no push."
fi
