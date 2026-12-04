#!/usr/bin/env bash
# Prefer environment variables (e.g. after `secretspec run --profile nightly`).
# Optional positional arg: path to a local secrets file (pilot fallback).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEFAULT_SECRETS_FILE="$ROOT_DIR/release/nightly-secrets.env"
if [ "$#" -gt 0 ]; then
  exec "$ROOT_DIR/scripts/ci-load-nightly-secrets.sh" "$1"
fi
if [ -f "$DEFAULT_SECRETS_FILE" ]; then
  exec "$ROOT_DIR/scripts/ci-load-nightly-secrets.sh" "$DEFAULT_SECRETS_FILE"
fi
exec "$ROOT_DIR/scripts/ci-load-nightly-secrets.sh"
