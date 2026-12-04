#!/usr/bin/env bash
# Materialize Nightly signing files for CI.
#
# Preference order:
# 1. Environment already holds PLEKTRA_NIGHTLY_* (e.g. secretspec run, or Actions env)
# 2. Optional local secrets file (local maintainer fallback)
# 3. Fail with a clear message
#
# Does not print secret values. Writes release/plektra-nightly.jks and
# release/keystore.properties under the repo root.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SECRETS_FILE="${1:-}"
RELEASE_DIR="$ROOT_DIR/release"
KEYSTORE_PATH="$RELEASE_DIR/plektra-nightly.jks"
KEYSTORE_PROPS_PATH="$RELEASE_DIR/keystore.properties"

required_vars=(
  PLEKTRA_NIGHTLY_KEYSTORE_B64
  PLEKTRA_NIGHTLY_KEYSTORE_PASSWORD
  PLEKTRA_NIGHTLY_KEY_ALIAS
  PLEKTRA_NIGHTLY_KEY_PASSWORD
)

have_all_env() {
  local var_name
  for var_name in "${required_vars[@]}"; do
    if [ -z "${!var_name:-}" ]; then
      return 1
    fi
  done
  return 0
}

if ! have_all_env && [ -n "$SECRETS_FILE" ] && [ -f "$SECRETS_FILE" ]; then
  set -a
  # shellcheck disable=SC1090
  source "$SECRETS_FILE"
  set +a
fi

if ! have_all_env; then
  echo "Nightly signing material is not in the environment." >&2
  echo "Run via: secretspec run --profile nightly -- $0" >&2
  echo "Or set PLEKTRA_NIGHTLY_KEYSTORE_B64 / _PASSWORD / _KEY_ALIAS / _KEY_PASSWORD" >&2
  echo "(GitHub Actions secrets remain a fallback until the peer store carries releases)." >&2
  exit 1
fi

mkdir -p "$RELEASE_DIR"
umask 077
printf '%s' "$PLEKTRA_NIGHTLY_KEYSTORE_B64" | base64 -d > "$KEYSTORE_PATH"

cat > "$KEYSTORE_PROPS_PATH" <<EOF
nightlyStoreFile=$(basename "$KEYSTORE_PATH")
nightlyStorePassword=$PLEKTRA_NIGHTLY_KEYSTORE_PASSWORD
nightlyKeyAlias=$PLEKTRA_NIGHTLY_KEY_ALIAS
nightlyKeyPassword=$PLEKTRA_NIGHTLY_KEY_PASSWORD
EOF

printf 'keystore=%s\n' "$KEYSTORE_PATH"
printf 'keystore_properties=%s\n' "$KEYSTORE_PROPS_PATH"
