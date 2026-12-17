#!/usr/bin/env bash
# 02-get-nos3.sh: clones NOS3 with its submodules (this includes SpaceCOP).
# Usage: ./scripts/02-get-nos3.sh
set -euo pipefail

# --- config ---
NOS3_DIR="${NOS3_DIR:-$HOME/nos3}"
# Pinned to the commit this lab was built and tested against. `main` moves, so a
# later clone would not match the versions table in the README. Override with
# NOS3_REF=main to track upstream instead.
NOS3_REF="${NOS3_REF:-1dadc685}"
NOS3_REPO="${NOS3_REPO:-https://github.com/nasa/nos3.git}"
# --------------

say() { printf '\n==> %s\n' "$*"; }

# --- TODO 1: clone if not already there ---
if [[ -d "$NOS3_DIR/.git" ]]; then
  say "NOS3 already cloned at $NOS3_DIR; fetching updates"
  git -C "$NOS3_DIR" fetch --all --tags --prune
else
  say "Cloning NOS3 into $NOS3_DIR"
  git clone "$NOS3_REPO" "$NOS3_DIR"
fi

# --- TODO 2: check out the pinned ref ---
say "Checking out $NOS3_REF"
git -C "$NOS3_DIR" checkout "$NOS3_REF"
# Fast-forward only when the ref is a branch; a pinned SHA leaves a detached HEAD.
if git -C "$NOS3_DIR" symbolic-ref -q HEAD >/dev/null; then
  git -C "$NOS3_DIR" pull --ff-only
fi

# --- TODO 3: submodules ---
say "Initialising submodules (this pulls SpaceCOP; it takes a while)"
git -C "$NOS3_DIR" submodule update --init --recursive

# --- TODO 4: confirm SpaceCOP is present ---
say "Confirming SpaceCOP"
spacecop_line="$(git -C "$NOS3_DIR" submodule status --recursive | grep -i spacecop || true)"
if [[ -z "$spacecop_line" ]]; then
  printf 'FAIL: no SpaceCOP submodule found.\n' >&2
  printf '      Expected components/spacecop. Check that the submodule step above\n' >&2
  printf '      succeeded and that %s is recent enough to include it.\n' "$NOS3_REF" >&2
  exit 1
fi

# A leading '-' in submodule status means the submodule is not initialised.
if [[ "${spacecop_line#"${spacecop_line%%[![:space:]]*}"}" == -* ]]; then
  printf 'FAIL: SpaceCOP is registered but not initialised:\n  %s\n' "$spacecop_line" >&2
  exit 1
fi

# --- Checkpoint ---
printf '\nNOS3 commit:  %s\n' "$(git -C "$NOS3_DIR" rev-parse --short HEAD)"
printf 'SpaceCOP:     %s\n' "$spacecop_line"
printf '\nNext: ./scripts/03-build-launch.sh\n'
