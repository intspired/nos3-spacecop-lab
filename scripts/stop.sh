#!/usr/bin/env bash
# stop.sh: stops NOS3 cleanly.
# Usage: ./scripts/stop.sh
set -euo pipefail

NOS3_DIR="${NOS3_DIR:-$HOME/nos3}"

say() { printf '\n==> %s\n' "$*"; }

[[ -d "$NOS3_DIR" ]] || { printf 'FAIL: %s not found.\n' "$NOS3_DIR" >&2; exit 1; }
cd "$NOS3_DIR"

# Already stopped is not an error, so this is safe to run repeatedly.
say "make stop"
make stop || true

say "Checking for leftover NOS3 containers"
# VERIFY: NOS3 names its containers from the mission config, so adjust this filter
# if yours are not matched by 'nos3'.
leftover="$(docker ps --filter 'name=nos3' --format '{{.Names}}' || true)"
if [[ -n "$leftover" ]]; then
  printf 'Still running:\n%s\n' "$leftover" >&2
  printf '\nStop them with: docker stop %s\n' '$(docker ps --filter name=nos3 -q)' >&2
  exit 1
fi

printf 'No NOS3 containers running.\n'
