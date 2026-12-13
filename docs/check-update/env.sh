# Shared settings for the update-channel manual check. Sourced by every script.
# Override any of these in your shell before running a script, e.g.
#   SBS_PORT=8100 ./01-start-store.sh

# Where everything this check creates lives: the store's data, the agents, logs.
CHECK_DIR="${CHECK_DIR:-$HOME/sbs-update-check}"
SBS_PORT="${SBS_PORT:-8000}"
SBS_URL="http://localhost:${SBS_PORT}"

SKILL="update-check"          # the skill under test
TOOL="sbs_check_version"      # its one tool: prints the installed version
WEBDAV_SERVER="check-webdav"  # vNFS (WebDAV) server: follows the skill, policy auto
VMCP_SERVER="check-vmcp"      # vMCP server: follows the skill, policy notify

# The repository this file lives in (docs/check-update/ -> repo root).
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
VENV_PY="$REPO/.venv/bin/python"

AGENTS="$CHECK_DIR/agents"          # one fresh agent project directory per venue
VERSIONS="$CHECK_DIR/versions.tsv"  # version label -> skill UUID, written by 02-publish.sh

die() { echo "ERROR: $*" >&2; exit 1; }
say() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }

# Run the downloaded sbs CLI with its own config and cache, so an `sbs connect`
# you did earlier for another store cannot redirect it.
sbs_cli() {
  XDG_CONFIG_HOME="$CHECK_DIR/sbs-home/config" XDG_CACHE_HOME="$CHECK_DIR/sbs-home/cache" \
    SBS_URL="$SBS_URL" "$CHECK_DIR/bin/sbs" "$@"
}

# The store's JSON API.
api() { curl -fsS "$@"; }

need() { command -v "$1" >/dev/null 2>&1 || die "'$1' is not installed (see 00-setup-fedora.sh)"; }
