#!/usr/bin/env bash
# setup.sh: runs the whole lab setup, scripts/00 through scripts/04, in order.
# Usage: ./setup.sh
#
# Stops at the first step that fails and tells you which one it was, so you can
# fix that step and run ./setup.sh again. Every step is idempotent, so re-running
# is safe: already-installed packages, an existing clone and an already-applied
# config edit are all left alone.
set -uo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS_DIR="$REPO_DIR/scripts"

# The steps, in order: "<script>|<what it does>"
STEPS=(
  "00-check-host.sh|check the VM meets the requirements"
  "01-install-deps.sh|install Docker, Git and Python tooling"
  "02-get-nos3.sh|clone NOS3 and its submodules, including SpaceCOP"
  "03-build-launch.sh|create the venv and run make prep / make / make launch"
  "04-enable-spacecop.sh|switch to the SpaceCOP config and rebuild"
)

# How steps after 01 get to reach the Docker daemon. Set by setup_docker_access().
#   direct - this shell can already talk to Docker
#   sg     - re-run each step under `sg docker`, which starts it with the new group
#   shim   - put a `docker` wrapper that calls sudo on the PATH
DOCKER_MODE="direct"
SHIM_DIR="$REPO_DIR/.setup-docker-shim"

banner() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
note()   { printf '    %s\n' "$*"; }
err()    { printf '\033[1mERROR:\033[0m %s\n' "$*" >&2; }

docker_works() { docker info >/dev/null 2>&1; }

# Decide how to run the Docker-dependent steps without making the user log out.
#
# Adding a user to the docker group only affects new login sessions, so the shell
# running this script still has the old group list. Rather than stopping and
# asking for a logout, re-enter the group for each remaining step.
setup_docker_access() {
  if docker_works; then
    DOCKER_MODE="direct"
    note "Docker is reachable from this shell."
    return 0
  fi

  if ! command -v docker >/dev/null 2>&1; then
    err "docker is not installed even though step 01 reported success."
    return 1
  fi

  # `sg docker -c ...` runs a command with docker as an extra group, which is
  # exactly what a fresh login would give us, without the logout.
  # The membership test matters: `sg` asks for a group password when the user is
  # not a member, and a prompt mid-script is worse than falling through to sudo.
  if command -v sg >/dev/null 2>&1 \
     && getent group docker | grep -qE "(:|,)$(id -un)(,|$)" \
     && sg docker -c 'docker info' >/dev/null 2>&1; then
    DOCKER_MODE="sg"
    note "Docker group membership is not active in this shell yet."
    note "Running the remaining steps under 'sg docker' instead of asking for a logout."
    return 0
  fi

  # Fall back to calling Docker through sudo. A wrapper on the PATH covers the
  # `docker` calls that NOS3's own makefiles make, not just the ones here.
  if sudo docker info >/dev/null 2>&1; then
    local docker_bin
    docker_bin="$(command -v docker)"
    mkdir -p "$SHIM_DIR"
    cat > "$SHIM_DIR/docker" <<SHIM
#!/bin/sh
# Created by setup.sh so the build can reach Docker before the docker group
# membership becomes active. Safe to delete.
exec sudo $(printf '%q' "$docker_bin") "\$@"
SHIM
    chmod +x "$SHIM_DIR/docker"
    DOCKER_MODE="shim"
    note "Docker group membership is not active and 'sg' is unavailable."
    note "Running the remaining steps with a sudo wrapper for docker; sudo may prompt again."
    return 0
  fi

  err "Cannot reach the Docker daemon, with or without sudo."
  note "Check that it is running:  systemctl status docker"
  return 1
}

# Ask Docker what is running, under whichever access mode is in force.
docker_ps_names() {
  case "$DOCKER_MODE" in
    sg)   sg docker -c 'docker ps --format "{{.Names}}"' ;;
    shim) "$SHIM_DIR/docker" ps --format '{{.Names}}' ;;
    *)    docker ps --format '{{.Names}}' ;;
  esac
}

# Run one step under whichever Docker access mode is in force.
run_script() {
  local script="$1"
  case "$DOCKER_MODE" in
    sg)   sg docker -c "$(printf '%q' "$script")" ;;
    shim) PATH="$SHIM_DIR:$PATH" "$script" ;;
    *)    "$script" ;;
  esac
}

# --- make sure the steps are there and executable ---
[[ -d "$SCRIPTS_DIR" ]] || { err "No scripts/ directory next to setup.sh."; exit 1; }
for step in "${STEPS[@]}"; do
  script="$SCRIPTS_DIR/${step%%|*}"
  [[ -f "$script" ]] || { err "Missing $script"; exit 1; }
  [[ -x "$script" ]] || chmod +x "$script"
done
if [[ -f "$SCRIPTS_DIR/stop.sh" && ! -x "$SCRIPTS_DIR/stop.sh" ]]; then
  chmod +x "$SCRIPTS_DIR/stop.sh"
fi
# Sourced by the launch steps, so a missing copy only shows up mid-build.
[[ -f "$SCRIPTS_DIR/lib-launch.sh" ]] || { err "Missing $SCRIPTS_DIR/lib-launch.sh"; exit 1; }

banner "NOS3 + SpaceCOP lab setup"
note "Running ${#STEPS[@]} steps from $SCRIPTS_DIR"
note "The NOS3 build is long; leave this running."

total="${#STEPS[@]}"
n=0
for step in "${STEPS[@]}"; do
  name="${step%%|*}"
  what="${step#*|}"
  n=$(( n + 1 ))

  banner "Step $n of $total: $name — $what"

  run_script "$SCRIPTS_DIR/$name"
  status=$?
  if (( status != 0 )); then
    printf '\n'
    err "Step $n of $total failed: scripts/$name (exit $status)"
    note "What it was doing: $what"
    note "Fix the cause, then run ./setup.sh again — completed steps are skipped or repeat harmlessly."
    note "Or re-run just that step:  ./scripts/$name"
    exit "$status"
  fi

  # The docker group is created in 01, so work out how to reach Docker before 02.
  if [[ "$name" == "01-install-deps.sh" ]]; then
    banner "Checking Docker access"
    if ! setup_docker_access; then
      printf '\n'
      err "Step $n of $total succeeded but Docker is still unreachable: scripts/$name"
      note "Log out and back in (or reboot), then run ./setup.sh again."
      exit 1
    fi
  fi
done

# The launch steps check this for themselves, but setup.sh should not report that
# NOS3 is running on the strength of exit codes alone: `make launch` returns 0 even
# when the containers die on startup.
banner "Verifying NOS3 is running"
if ! running="$(docker_ps_names)"; then
  printf '\n'
  err "All $total steps completed but Docker could not be queried, so NOS3 is unverified."
  note "If docker only works with sudo, log out and back in (or reboot) so your docker"
  note "group membership takes effect, then run ./scripts/03-build-launch.sh."
  exit 1
fi
if [[ -z "$running" ]]; then
  printf '\n'
  err "All $total steps completed but no containers are running: NOS3 is not up."
  note "Find out why with:  docker ps -a"
  note "                    docker logs <container>"
  note "Then bring it back up with:  ./scripts/03-build-launch.sh"
  exit 1
fi
note "Running containers:"
printf '%s\n' "$running" | sed 's/^/      /'

banner "All $total steps completed"
cat <<'MSG'
    NOS3 is running with SpaceCOP enabled.

    Check:  COSMOS shows the spacecraft connected with telemetry counters
            increasing, and the cFS terminal shows the SpaceCOP app initialising.

    Stop:   ./scripts/stop.sh
    Revert: ./scripts/04-enable-spacecop.sh --revert
MSG
