#!/usr/bin/env bash
# lib-launch.sh: helpers shared by the scripts that launch NOS3 (03 and 04).
# Not runnable on its own; source it.

# NOS3 runs its GUI apps (COSMOS, the cFS terminals) inside containers that draw on
# the host's X server, so the containers have to be allowed to connect to it.
# Without this the launch looks like it worked and then no windows ever open.
launch_allow_x11() {
  if ! command -v xhost >/dev/null 2>&1; then
    printf 'WARN: xhost not found (apt-get install x11-xserver-utils).\n' >&2
    printf '      Containers may not be able to open windows.\n' >&2
    return 0
  fi
  if ! xhost +local:docker; then
    printf 'WARN: xhost +local:docker failed. If you are not on the VM desktop there is\n' >&2
    printf '      no X server to grant access to, and no windows will open.\n' >&2
  fi
}

# `make launch` exits 0 even when the containers fall over on startup, so running
# containers are the only real evidence that NOS3 came up. Callers rely on this
# returning non-zero to stop before reporting success.
launch_verify_running() {
  if ! docker ps >/dev/null 2>&1; then
    printf 'FAIL: cannot talk to the Docker daemon, so the launch cannot be verified.\n' >&2
    printf '      If docker only works with sudo, log out and back in (or reboot) so that\n' >&2
    printf '      your docker group membership takes effect, then run this script again.\n' >&2
    return 1
  fi

  local running
  running="$(docker ps --format '{{.Names}}')"
  if [[ -z "$running" ]]; then
    printf 'FAIL: make launch finished but no containers are running, so NOS3 is not up.\n' >&2
    printf '      Find out why with:  docker ps -a\n' >&2
    printf '                          docker logs <container>\n' >&2
    return 1
  fi

  printf '\nRunning containers:\n%s\n' "$running"
}
