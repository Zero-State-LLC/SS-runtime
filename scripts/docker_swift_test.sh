#!/usr/bin/env bash
# Run SurveillanceCore + SurveillanceAutopilot SwiftPM tests on Linux (x86_64 / arm64)
# inside an official Swift 6 container without polluting host `.build/` artifacts.
set -euo pipefail
cd "$(dirname "$0")/.."

IMAGE="${SS_SWIFT_DOCKER_IMAGE:-swift:6.1-noble}"
BUILD_VOLUME="${SS_SWIFT_DOCKER_VOLUME:-ss-runtime-swift-linux-build}"
OUT_HOST="${SS_DOCKER_OUT_DIR:-/tmp/ss-docker-out}"
mkdir -p "$OUT_HOST"
chmod 777 "$OUT_HOST" 2>/dev/null || true

env_args=()
for var in SS_PACING_SEEDS SS_PACING_REPORT SS_HEAT_SEEDS SS_HEAT_LEGAL_SEEDS SS_HEAT_ALL_PROFILES SS_HEAT_REPORT SS_RECEIPT_TEST_DIR; do
  if [ -n "${!var:-}" ]; then
    env_args+=(-e "$var=${!var}")
  fi
done

swift_args=()
while [ $# -gt 0 ]; do
  case "$1" in
    --env)
      env_args+=(-e "$2")
      shift 2
      ;;
    *)
      swift_args+=("$1")
      shift
      ;;
  esac
done

exec docker run --rm \
  -v "$PWD:/workspace:ro" \
  -v "$BUILD_VOLUME:/build" \
  -v "$OUT_HOST:/out" \
  -w /workspace \
  "${env_args[@]}" \
  "$IMAGE" \
  swift test --scratch-path /build "${swift_args[@]}"
