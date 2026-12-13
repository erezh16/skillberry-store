#!/usr/bin/env bash
# One-time setup on Fedora (tested target: Fedora 44). Run from a clone of the
# update-channel branch:
#
#   git clone -b update-channel https://github.com/erezh16/skillberry-store.git
#   cd skillberry-store && docs/check-update/00-setup-fedora.sh
#
# Installs the system packages, creates the repo's Python 3.11 virtualenv,
# builds the web UI and the sbs CLI for this machine. Safe to re-run.
set -euo pipefail
source "$(dirname "$0")/env.sh"

say "System packages (sudo dnf)"
# uv: fetches Python 3.11 (Fedora 44's python3 is 3.14; the store's NFS library
# needs <= 3.12). golang: builds the sbs CLI. nodejs/npm: the UI build and npx.
# rclone + fuse3: mounts the WebDAV export as a directory.
sudo dnf install -y git make uv golang nodejs npm rclone fuse3 jq curl

cd "$REPO"

say "Python 3.11 virtualenv in $REPO/.venv"
if [ ! -x .venv/bin/python ] || ! .venv/bin/python -c 'import sys; sys.exit(sys.version_info[:2] != (3, 11))'; then
  uv venv --seed --python 3.11 .venv
fi
# shellcheck disable=SC1091
source .venv/bin/activate
make install-requirements

say "Web UI bundle"
make ui-build

say "sbs CLI for this machine (served by the store at /cli/download)"
case "$(uname -m)" in
  x86_64) PLATFORM=linux-amd64 ;;
  aarch64 | arm64) PLATFORM=linux-arm64 ;;
  *) die "unsupported architecture $(uname -m)" ;;
esac
make cli-dist CLI_PLATFORMS="$PLATFORM"

say "Setup done. Next: docs/check-update/01-start-store.sh"
