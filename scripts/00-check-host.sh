#!/usr/bin/env bash
# 00-check-host.sh: checks the Ubuntu VM is ready before installing anything.
# Usage: ./scripts/00-check-host.sh
set -euo pipefail

# --- config (override via environment) ---
# VERIFY: set these to the values you actually tested. The NOS3 docs do not name a
# supported Ubuntu release, so this is your choice, not an upstream requirement.
EXPECTED_UBUNTU="${EXPECTED_UBUNTU:-22.04}"
MIN_RAM_GB="${MIN_RAM_GB:-8}"      # NOS3 docs: "8192 MB of memory will suffice"
MIN_DISK_GB="${MIN_DISK_GB:-32}"   # NOS3 docs: 32 GB may work, 64 GB+ recommended
CONNECTIVITY_URL="${CONNECTIVITY_URL:-https://download.docker.com}"
# -----------------------------------------

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
warn() { printf 'WARN: %s\n' "$*" >&2; }
ok()   { printf 'OK:   %s\n' "$*"; }

# --- TODO 1: Ubuntu version ---
[[ -r /etc/os-release ]] || fail "/etc/os-release not found; this does not look like Ubuntu."
# shellcheck disable=SC1091
distro_id="$(. /etc/os-release && printf '%s' "${ID:-}")"
distro_ver="$(. /etc/os-release && printf '%s' "${VERSION_ID:-}")"

[[ "$distro_id" == "ubuntu" ]] || fail "Expected Ubuntu, found '${distro_id:-unknown}'."
if [[ "$distro_ver" != "$EXPECTED_UBUNTU" ]]; then
  fail "Ubuntu $EXPECTED_UBUNTU was tested, this VM is $distro_ver.
      Re-run with EXPECTED_UBUNTU=$distro_ver to proceed anyway."
fi
ok "Ubuntu $distro_ver"

# --- TODO 2: RAM and disk ---
ram_kb="$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)"
ram_gb=$(( ram_kb / 1024 / 1024 ))
if (( ram_gb < MIN_RAM_GB )); then
  warn "RAM is ${ram_gb} GB, below the ${MIN_RAM_GB} GB minimum. The build may fail or thrash."
else
  ok "RAM ${ram_gb} GB"
fi

disk_gb="$(df -BG --output=avail "$HOME" | tail -n1 | tr -dc '0-9')"
if (( disk_gb < MIN_DISK_GB )); then
  warn "Free disk in \$HOME is ${disk_gb} GB, below the ${MIN_DISK_GB} GB minimum.
      Docker images and the flight build are large; 64 GB+ is recommended."
else
  ok "Free disk ${disk_gb} GB"
fi

# --- TODO 3: connectivity (the build pulls Docker images) ---
if curl -fsS --max-time 15 -o /dev/null "$CONNECTIVITY_URL"; then
  ok "Internet reachable ($CONNECTIVITY_URL)"
else
  fail "Cannot reach $CONNECTIVITY_URL. The build pulls Docker images and needs network access."
fi

printf '\nAll checks passed. Next: ./scripts/01-install-deps.sh\n'
