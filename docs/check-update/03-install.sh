#!/usr/bin/env bash
# Install the skill into a fresh agent, one agent project directory per venue:
#
#   ./03-install.sh            all four venues
#   ./03-install.sh cli        just one: npx | cli | webdav | vmcp
#
# Each agent is a Claude Code project directory under $CHECK_DIR/agents/<venue>/,
# with the skill in .claude/skills/update-check/ (vMCP: an .mcp.json instead).
#
#   venue   how it gets the skill                          how it gets an update
#   npx     npx skills add <store>/pub/update-check        you run: npx skills update      (manual)
#   cli     sbs export-anthropic-skill, unzipped           you run: ./03-install.sh cli    (manual pull)
#   webdav  a vNFS WebDAV server following the skill,      automatic (update_policy=auto)
#           mounted with rclone
#   vmcp    a vMCP server following the skill              held as pending; you approve it in the
#                                                          GUI with "Apply update" (update_policy=notify)
set -euo pipefail
source "$(dirname "$0")/env.sh"
need jq

install_npx() {
  need npx
  say "npx: installing into $AGENTS/npx"
  mkdir -p "$AGENTS/npx"
  # The store hands out the exact command; ask it rather than composing one.
  local cmd
  cmd=$(api "$SBS_URL/skills/${SKILL}?fields=name,_npx_install" | jq -r ._npx_install)
  [ -n "$cmd" ] && [ "$cmd" != null ] || die "the store returned no npx install command"
  echo "running: $cmd"
  (cd "$AGENTS/npx" && eval "npx -y ${cmd#npx }")
}

install_cli() {
  say "cli: downloading sbs from the store, exporting the skill into $AGENTS/cli"
  mkdir -p "$CHECK_DIR/bin" "$AGENTS/cli/.claude/skills"
  if [ ! -x "$CHECK_DIR/bin/sbs" ]; then
    local platform
    case "$(uname -m)" in x86_64) platform=linux-amd64 ;; *) platform=linux-arm64 ;; esac
    curl -fsSL "$SBS_URL/cli/download?platform=$platform" -o "$CHECK_DIR/bin/sbs"
    chmod +x "$CHECK_DIR/bin/sbs"
  fi
  sbs_cli export-anthropic-skill "$SKILL" >"$CHECK_DIR/cli-export.zip"
  # Replace the installed copy with the export (python: unzip is not always installed).
  rm -rf "$AGENTS/cli/.claude/skills/$SKILL"
  python3 -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' \
    "$CHECK_DIR/cli-export.zip" "$AGENTS/cli/.claude/skills"
  echo "installed: $(find "$AGENTS/cli/.claude/skills/$SKILL" -type f | sed "s|$AGENTS/cli/||" | tr '\n' ' ')"
}

ensure_server() {  # kind name policy
  local kind=$1 name=$2 policy=$3
  if ! api "$SBS_URL/${kind}_servers/${name}" >/dev/null 2>&1; then
    local extra=()
    [ "$kind" = vnfs ] && extra=(--data-urlencode "protocol=webdav")
    api -G -X POST "$SBS_URL/${kind}_servers/" \
      --data-urlencode "name=${name}" \
      --data-urlencode "skill_uuid_or_name=${SKILL}" \
      --data-urlencode "update_policy=${policy}" \
      --data-urlencode "description=update-channel manual check" "${extra[@]}" >/dev/null
  fi
  api "$SBS_URL/${kind}_servers/${name}" \
    | jq -r '"  \(.name): port \(.port), follows \(.skill_uuid_or_name), policy \(.update_policy), serves \(.served_uuid)"'
}

install_webdav() {
  say "webdav: a vNFS WebDAV server following ${SKILL} (policy auto), mounted into $AGENTS/webdav"
  ensure_server vnfs "$WEBDAV_SERVER" auto
  local port mnt
  port=$(api "$SBS_URL/vnfs_servers/${WEBDAV_SERVER}" | jq -r .port)
  mnt="$AGENTS/webdav/.claude/skills/$SKILL"
  mkdir -p "$mnt"
  if mountpoint -q "$mnt"; then
    echo "already mounted: $mnt"
  else
    need rclone
    # --dir-cache-time 1s: re-list soon after a swap, so the mount shows a new version
    # within a second or two (rclone's default caches listings for 5 minutes).
    rclone mount :webdav: "$mnt" --webdav-url="http://localhost:${port}/${SKILL}" \
      --read-only --dir-cache-time 1s --vfs-cache-mode off --daemon || true
    sleep 1
    mountpoint -q "$mnt" && echo "mounted http://localhost:${port}/${SKILL} on $mnt" \
      || echo "WARNING: the mount failed; 04-proof.sh will read the files over HTTP instead"
  fi
}

install_vmcp() {
  say "vmcp: a vMCP server following ${SKILL} (policy notify), registered in $AGENTS/vmcp/.mcp.json"
  ensure_server vmcp "$VMCP_SERVER" notify
  local port
  port=$(api "$SBS_URL/vmcp_servers/${VMCP_SERVER}" | jq -r .port)
  mkdir -p "$AGENTS/vmcp"
  # Claude Code picks this up as a project MCP server (optional agent check in README).
  jq -n --arg url "http://localhost:${port}/sse" \
    '{mcpServers: {"update-check": {type: "sse", url: $url}}}' >"$AGENTS/vmcp/.mcp.json"
  echo "MCP endpoint: http://localhost:${port}/sse"
}

case "${1:-all}" in
  npx) install_npx ;;
  cli) install_cli ;;
  webdav) install_webdav ;;
  vmcp) install_vmcp ;;
  all) install_npx; install_cli; install_webdav; install_vmcp ;;
  *) die "usage: $0 [npx|cli|webdav|vmcp|all]" ;;
esac
say "Next: $(dirname "$0")/04-proof.sh"
