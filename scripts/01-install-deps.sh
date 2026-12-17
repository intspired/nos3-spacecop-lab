#!/usr/bin/env bash
# 01-install-deps.sh: installs Docker, Git and Python tooling inside the VM.
# Usage: ./scripts/01-install-deps.sh   (asks for sudo; log out and back in afterwards)
set -euo pipefail

say() { printf '\n==> %s\n' "$*"; }

# --- TODO 1: NOS3 prerequisites (git, python3-pip, python3-venv, python3-dev) ---
# apt-get install is already idempotent: packages present are left alone.
say "Installing Git and Python tooling"
sudo apt-get update
sudo apt-get install -y git python3-pip python3-venv python3-dev

# --- TODO 2: Docker Engine, per docker.com's official Ubuntu steps ---
if command -v docker >/dev/null 2>&1; then
  say "Docker already installed ($(docker --version)); skipping"
else
  say "Installing Docker Engine from the official Docker apt repository"
  sudo apt-get install -y ca-certificates curl
  sudo install -m 0755 -d /etc/apt/keyrings
  sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
    -o /etc/apt/keyrings/docker.asc
  sudo chmod a+r /etc/apt/keyrings/docker.asc

  # NOTE: the NOS3 install page omits this repository line, but docker-ce is not in
  # the Ubuntu archive, so apt cannot resolve it without the repo being added.
  printf 'deb [arch=%s signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu %s stable\n' \
    "$(dpkg --print-architecture)" \
    "$(. /etc/os-release && printf '%s' "$VERSION_CODENAME")" \
    | sudo tee /etc/apt/sources.list.d/docker.list >/dev/null

  sudo apt-get update
  sudo apt-get install -y \
    docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi

# --- TODO 3: docker group ---
say "Ensuring the docker group exists and includes the current user"
sudo groupadd -f docker
if id -nG "$(id -un)" | tr ' ' '\n' | grep -qx docker; then
  printf 'Already in the docker group.\n'
else
  sudo usermod -aG docker "$(id -un)"
  printf 'Added to the docker group.\n'
fi

# --- TODO 4: re-login reminder ---
cat <<'MSG'

==> Log out and back in (or reboot) before continuing.

    Group membership is only picked up on a new login session, so `docker`
    will still need sudo until you do.

    Checkpoint after re-login:  docker run hello-world
    Then continue with:         ./scripts/02-get-nos3.sh
MSG
