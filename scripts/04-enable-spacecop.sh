#!/usr/bin/env bash
# 04-enable-spacecop.sh: switches the mission config to the SpaceCOP spacecraft config and rebuilds.
# Usage: ./scripts/04-enable-spacecop.sh [--revert]
#   --revert  restore the original mission config from the backup, then rebuild
set -euo pipefail

NOS3_DIR="${NOS3_DIR:-$HOME/nos3}"
MISSION_CFG="$NOS3_DIR/cfg/nos3-mission.xml"
SPACECOP_SC_CFG="spacecraft/sc-research-config.xml"
BACKUP="$MISSION_CFG.orig"
VENV_DIR="${VENV_DIR:-$NOS3_DIR/.venv}"

revert=0
case "${1:-}" in
  --revert) revert=1 ;;
  "")       ;;
  *)        printf 'Usage: %s [--revert]\n' "$0" >&2; exit 2 ;;
esac

say() { printf '\n==> %s\n' "$*"; }

# shellcheck source=scripts/lib-launch.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib-launch.sh"

[[ -f "$MISSION_CFG" ]] || { printf 'FAIL: %s not found. Run ./scripts/02-get-nos3.sh first.\n' "$MISSION_CFG" >&2; exit 1; }

rebuild() {
  cd "$NOS3_DIR"
  if [[ -d "$VENV_DIR" ]]; then
    set +u
    # shellcheck disable=SC1091
    source "$VENV_DIR/bin/activate"
    set -u
  fi
  # --- TODO 3: stop if running, then clean, build, launch ---
  say "make stop (ignored if nothing is running)"
  make stop || true
  say "make clean"
  make clean
  say "make"
  make
  say "xhost +local:docker"
  launch_allow_x11
  say "make launch"
  make launch
  say "Checking that containers are running"
  launch_verify_running
}

# --- TODO 4: --revert ---
if (( revert )); then
  [[ -f "$BACKUP" ]] || { printf 'FAIL: no backup at %s; nothing to revert to.\n' "$BACKUP" >&2; exit 1; }
  say "Restoring $MISSION_CFG from backup"
  cp -- "$BACKUP" "$MISSION_CFG"
  grep -n 'sc-1-cfg' -- "$MISSION_CFG"
  rebuild
  printf '\nReverted to the original spacecraft config.\n'
  exit 0
fi

# --- TODO 1: back up before changing ---
# Written once, so the backup always holds the pristine config no matter how
# many times this script runs.
if [[ -f "$BACKUP" ]]; then
  say "Backup already exists at $BACKUP; leaving it alone"
else
  say "Backing up $MISSION_CFG to $BACKUP"
  cp -- "$MISSION_CFG" "$BACKUP"
fi

# --- TODO 2: point sc-1-cfg at the SpaceCOP (research) spacecraft config ---
if grep -q "<sc-1-cfg>$SPACECOP_SC_CFG</sc-1-cfg>" -- "$MISSION_CFG"; then
  say "sc-1-cfg already set to $SPACECOP_SC_CFG; no edit needed"
else
  say "Setting sc-1-cfg to $SPACECOP_SC_CFG"
  sed -i -E "s#<sc-1-cfg>[^<]*</sc-1-cfg>#<sc-1-cfg>$SPACECOP_SC_CFG</sc-1-cfg>#" -- "$MISSION_CFG"
fi

# Confirm the edit landed before spending time on a rebuild.
if ! grep -q "<sc-1-cfg>$SPACECOP_SC_CFG</sc-1-cfg>" -- "$MISSION_CFG"; then
  printf 'FAIL: could not set sc-1-cfg in %s. Current value:\n' "$MISSION_CFG" >&2
  grep -n 'sc-1-cfg' -- "$MISSION_CFG" >&2 || true
  printf 'Restore with: cp %s %s\n' "$BACKUP" "$MISSION_CFG" >&2
  exit 1
fi
grep -n 'sc-1-cfg' -- "$MISSION_CFG"

rebuild

cat <<'MSG'

==> SpaceCOP enabled.

    Check:  the flight software (cFS) terminal shows the SpaceCOP app
            initialising during startup.

    Revert: ./scripts/04-enable-spacecop.sh --revert
    Stop:   ./scripts/stop.sh
MSG
