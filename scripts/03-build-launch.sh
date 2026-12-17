#!/usr/bin/env bash
# 03-build-launch.sh: builds NOS3 and launches it.
# Usage: ./scripts/03-build-launch.sh [--prep]
#   --prep  force `make prep` to run again (normally only the first time)
set -euo pipefail

NOS3_DIR="${NOS3_DIR:-$HOME/nos3}"
VENV_DIR="${VENV_DIR:-$NOS3_DIR/.venv}"
PREP_STAMP="$NOS3_DIR/.nos3-prep-done"

force_prep=0
case "${1:-}" in
  --prep) force_prep=1 ;;
  "")     ;;
  *)      printf 'Usage: %s [--prep]\n' "$0" >&2; exit 2 ;;
esac

say() { printf '\n==> %s\n' "$*"; }

# shellcheck source=scripts/lib-launch.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib-launch.sh"

[[ -d "$NOS3_DIR" ]] || { printf 'FAIL: %s not found. Run ./scripts/02-get-nos3.sh first.\n' "$NOS3_DIR" >&2; exit 1; }
cd "$NOS3_DIR"

# --- TODO 1: Python venv ---
if [[ -d "$VENV_DIR" ]]; then
  say "Reusing venv at $VENV_DIR"
else
  say "Creating venv at $VENV_DIR"
  python3 -m venv "$VENV_DIR"
fi
# `activate` reads unset variables such as PS1, so relax -u just for the source.
set +u
# shellcheck disable=SC1091
source "$VENV_DIR/bin/activate"
set -u

# --- TODO 2: make targets, in order ---
# VERIFY: the NOS3 install page lists `make prep` BEFORE creating the venv, while
# this script activates the venv first. Both orders have been reported to work;
# if prep fails, try running `make prep` outside the venv.
if (( force_prep )) || [[ ! -f "$PREP_STAMP" ]]; then
  say "make prep (first run only; re-run this script with --prep to force it)"
  make prep
  touch "$PREP_STAMP"
else
  say "make prep already done; skipping (use --prep to force)"
fi

say "make (the first build pulls images and takes a long time)"
make

say "xhost +local:docker"
launch_allow_x11

say "make launch"
make launch

say "Checking that containers are running"
launch_verify_running

# --- TODO 3: what to check next ---
cat <<'MSG'

==> Launched.

    Check:  the COSMOS ground station comes up and shows the spacecraft
            connected, with telemetry counters increasing.

    Stop:   ./scripts/stop.sh
    Next:   ./scripts/04-enable-spacecop.sh
MSG
