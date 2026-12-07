# SecretSpec peer pilot (Phase 3)

Plektra shared secrets (speech API keys and Nightly keystore material) move onto
an out-of-process `peer://plektra` store. Relays are dumb: a private git repo
holds signed ciphertext op bundles only. Live SQLite replicas stay on each
machine and must never be committed.

Project config: [`secretspec.toml`](../secretspec.toml).  
Relay repo: [`djbclark/plektra-secrets`](https://github.com/djbclark/plektra-secrets) (`git@github.com:djbclark/plektra-secrets.git`).

GitHub Actions repository secrets remain the **fallback** for Nightly signing
until the peer store has carried real releases. Do not delete Actions secrets
in this pilot.

PIV / hardware signing keys stay on hardware and are out of scope for any store.

## Prerequisites

- SecretSpec ≥ 0.21 (fork `frdminc/sudo-secretspec` `sudo-main` is fine)
- `secretspec-peer` installed (same tap / Linux artifact as the fork)
- System SQLite; system `git` for the `git:` relay
- SSH access to the private relay for maintainer devices (CI uses a read-only token + CI identity)

```sh
secretspec-peer setup --executable "$(command -v secretspec-peer)"
```

`setup` writes the user `providers.d` claim explicitly. Packages must not write
claims silently.

## Maintainer: init store and policy

Once per store:

```sh
secretspec-peer init plektra --relay git@github.com:djbclark/plektra-secrets.git
secretspec-peer policy plektra --profile dev --readers maintainers,contributors,ci-debug --writers maintainers
secretspec-peer policy plektra --profile nightly --readers maintainers,ci-nightly --writers maintainers
```

Populate values (never commit them):

```sh
secretspec set OPENAI_API_KEY --profile dev
secretspec set OPENROUTER_API_KEY --profile dev
secretspec set PLEKTRA_NIGHTLY_KEYSTORE_B64 --profile nightly
secretspec set PLEKTRA_NIGHTLY_KEYSTORE_PASSWORD --profile nightly
secretspec set PLEKTRA_NIGHTLY_KEY_ALIAS --profile nightly
secretspec set PLEKTRA_NIGHTLY_KEY_PASSWORD --profile nightly
secretspec-peer sync plektra
```

## Collaborator: join

```sh
secretspec-peer join plektra --relay git@github.com:djbclark/plektra-secrets.git --as github:<you>
# Maintainer:
secretspec-peer approve plektra github:<you>
secretspec-peer sync plektra
```

## Everyday local use

Prefer `secretspec run` so the environment is populated before scripts run.
Device serial / package can still come from a gitignored `.env` for convenience.

```sh
# Speech import into a debug build
secretspec run --profile dev -- python3 scripts/setup-speech.py --device <serial>

# Debug install / restore (keys from the environment; .env overlays optional device fields)
secretspec run --profile dev -- python3 scripts/debug_device.py --device <serial> install path/to/app-nightly-debug.apk

# Local Nightly release signing material
secretspec run --profile nightly -- ./scripts/materialize-nightly-keystore.sh
secretspec run --profile nightly -- ./scripts/build-nightly.sh 26.10
```

Scripts also accept an already-exported environment (for example after
`secretspec check`) and keep `.env` / `release/nightly-secrets.env` as local
fallbacks during the pilot.

Optional device-only `.env` (no shared secrets required there once the peer store is live):

```sh
cp .env.example .env
chmod 600 .env
# ANDROID_SERIAL=...  ANDROID_PACKAGE=rocks.pkb.plektra.nightly
```

## Conflicts

Shared secrets use single-provider `providers = ["team"]` routes so a conflict
fails closed:

```text
Provider protocol error: conflict
```

(Seen in the 2026-12-05 two-device drill; the exact wording can change between
`secretspec-peer` builds. The read exits non-zero either way.)

Inspect and resolve with peer tooling (never paste values into chat or tickets).
`--keep` takes the **head op id** of the version to keep, as listed by
`conflicts`, not an `author@device` name:

```sh
secretspec-peer status plektra
secretspec-peer conflicts plektra
secretspec-peer resolve plektra/dev/OPENAI_API_KEY --store plektra --keep <head-op-id>
secretspec-peer sync plektra
```

## CI identities

Mint one read-only identity per workflow trust level. Store the identity blob as
a single Actions secret; do not put plaintext profile secrets into new Actions
secrets for the peer path.

```sh
secretspec-peer ci-identity plektra ci-nightly --profile nightly
# Optional later: secretspec-peer ci-identity plektra ci-debug --profile dev
```

Configure on `plektra-djbclark` (repository settings → Secrets):

| Actions secret | Purpose |
| --- | --- |
| `SECRETSPEC_PEER_IDENTITY` | CI identity bundle for Nightly (`ci-nightly`) |
| `PLEKTRA_SECRETS_RELAY_TOKEN` | Fine-grained PAT (or deploy key via SSH) with **read-only** access to `djbclark/plektra-secrets` |

When `SECRETSPEC_PEER_IDENTITY` is set, [`.github/workflows/debug.yml`](../.github/workflows/debug.yml)
checks out the relay read-only, sets `SECRETSPEC_PEER_STORE=plektra` and
`SECRETSPEC_PEER_RELAY=dir:…`, runs `secretspec-peer ci-bootstrap` (fresh-runner
replica; sudo-secretspec #46), then materializes Nightly signing via
`secretspec run --profile nightly`. If the peer path is not configured or fails
to produce the four Nightly variables, the workflow falls back to the existing
`PLEKTRA_NIGHTLY_*` Actions secrets.

Stable release and Play upload workflows keep their current Actions secrets;
those profiles are not part of this pilot.

## Relay hygiene

- Commit only op bundles under the layout written by `secretspec-peer`.
- Never commit `replica.db`, identities, `.env`, or keystores to the relay or to this app repo.
- Keep `plektra-secrets` private.

## Pilot checklist (human)

1. Confirm `djbclark/plektra-secrets` exists and stays private (created for this pilot if missing).
2. On a maintainer machine: `secretspec-peer setup`, `init` / `policy`, then set real `dev` and `nightly` values and `sync`.
3. Second person: `join` → maintainer `approve` → both can `secretspec run --profile dev`.
4. Two-person rotation drill: both rotate the same key offline, `sync`, confirm a conflict, then `resolve` and re-run a script.
5. Mint `ci-nightly`, set `SECRETSPEC_PEER_IDENTITY` + relay read token, run `debug.yml`, confirm Nightly signs from the store.
6. Only after the peer store has carried real releases: remove Nightly Actions secret fallbacks (out of scope for the wiring PR).
