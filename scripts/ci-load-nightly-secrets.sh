#!/usr/bin/env bash
# Materialize Nightly signing files for CI / local peer pilot.
#
# Preference order:
# 1. Environment already holds PLEKTRA_NIGHTLY_* (e.g. secretspec run, or Actions env)
# 2. Optional local secrets file fills only missing keys (never overwrites env)
# 3. Fail with a clear message
#
# Does not print secret values. Writes release/plektra-nightly.jks and upserts
# only Nightly keys in release/keystore.properties (preserves stable/play keys).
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

# Source a KEY=value file, but keep any required vars already present in the environment.
fill_missing_from_secrets_file() {
  local file="$1"
  local keep_b64 keep_password keep_alias keep_key_password
  keep_b64="${PLEKTRA_NIGHTLY_KEYSTORE_B64-}"
  keep_password="${PLEKTRA_NIGHTLY_KEYSTORE_PASSWORD-}"
  keep_alias="${PLEKTRA_NIGHTLY_KEY_ALIAS-}"
  keep_key_password="${PLEKTRA_NIGHTLY_KEY_PASSWORD-}"

  set -a
  # shellcheck disable=SC1090
  source "$file"
  set +a

  if [ -n "$keep_b64" ]; then
    PLEKTRA_NIGHTLY_KEYSTORE_B64="$keep_b64"
  fi
  if [ -n "$keep_password" ]; then
    PLEKTRA_NIGHTLY_KEYSTORE_PASSWORD="$keep_password"
  fi
  if [ -n "$keep_alias" ]; then
    PLEKTRA_NIGHTLY_KEY_ALIAS="$keep_alias"
  fi
  if [ -n "$keep_key_password" ]; then
    PLEKTRA_NIGHTLY_KEY_PASSWORD="$keep_key_password"
  fi
  export PLEKTRA_NIGHTLY_KEYSTORE_B64 PLEKTRA_NIGHTLY_KEYSTORE_PASSWORD
  export PLEKTRA_NIGHTLY_KEY_ALIAS PLEKTRA_NIGHTLY_KEY_PASSWORD
}

upsert_nightly_keystore_props() {
  local tmp
  tmp="$(mktemp)"
  if [ -f "$KEYSTORE_PROPS_PATH" ]; then
    awk '
      /^(nightlyStoreFile|nightlyStorePassword|nightlyKeyAlias|nightlyKeyPassword)=/ { next }
      { print }
    ' "$KEYSTORE_PROPS_PATH" > "$tmp"
  else
    : > "$tmp"
  fi
  {
    cat "$tmp"
    printf 'nightlyStoreFile=%s\n' "$(basename "$KEYSTORE_PATH")"
    printf 'nightlyStorePassword=%s\n' "$PLEKTRA_NIGHTLY_KEYSTORE_PASSWORD"
    printf 'nightlyKeyAlias=%s\n' "$PLEKTRA_NIGHTLY_KEY_ALIAS"
    printf 'nightlyKeyPassword=%s\n' "$PLEKTRA_NIGHTLY_KEY_PASSWORD"
  } > "$KEYSTORE_PROPS_PATH"
  rm -f "$tmp"
}

if ! have_all_env && [ -n "$SECRETS_FILE" ] && [ -f "$SECRETS_FILE" ]; then
  fill_missing_from_secrets_file "$SECRETS_FILE"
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
upsert_nightly_keystore_props

printf 'keystore=%s\n' "$KEYSTORE_PATH"
printf 'keystore_properties=%s\n' "$KEYSTORE_PROPS_PATH"
