#!/usr/bin/env bash
# Proof, per venue, that the skill is installed, that it can be used, and which
# version it is. Run it after every step:  ./04-proof.sh   (or ./04-proof.sh vmcp)
#
# For each venue it prints:
#   installed  the version the agent's copy of SKILL.md says it is ("VERSION vN"),
#              with the store UUID of that version
#   used       the output of actually running the skill's tool, the way the agent
#              would: scripts/sbs_check_version.py for file venues, an MCP tool
#              call for vMCP. It must print the same version.
#   store      for the server venues, what the store says the server serves, and
#              any pending update
set -euo pipefail
source "$(dirname "$0")/env.sh"
need jq

uuid_of() { awk -F'\t' -v l="$1" '$1 == l {print $2}' "$VERSIONS" 2>/dev/null | tail -1; }
label_of() { awk -F'\t' -v u="$1" '$2 == u {print $1}' "$VERSIONS" 2>/dev/null | tail -1; }
label_in() { grep -o 'VERSION v[0-9]*' | head -1 | cut -d' ' -f2; }

verdict() {  # installed-label used-output
  if [ -n "$1" ] && [ "$2" = "$SKILL $1" ]; then echo "OK: installed and usable, $1"; else echo "MISMATCH or missing"; fi
}

proof_dir() {  # venue skill-dir
  local venue=$1 dir=$2
  say "$venue  ($dir)"
  if [ ! -f "$dir/SKILL.md" ]; then echo "  not installed"; return; fi
  local label out
  label=$(label_in <"$dir/SKILL.md")
  out=$(cd "$dir" && python3 "scripts/${TOOL}.py" 2>&1 || true)
  echo "  installed: $label ($(uuid_of "$label"))"
  echo "  used:      python3 scripts/${TOOL}.py -> $out"
  echo "  $(verdict "$label" "$out")"
}

proof_npx() { proof_dir "npx    [manual: npx skills update]" "$AGENTS/npx/.claude/skills/$SKILL"; }
proof_cli() { proof_dir "cli    [manual: 03-install.sh cli]" "$AGENTS/cli/.claude/skills/$SKILL"; }

server_state() {  # kind name
  api "$SBS_URL/${1}_servers/${2}" | jq -r '"  store:     serves \(.served_uuid) (follow_status \(.follow_status), policy \(.update_policy))" + (if .pending_uuid then ", PENDING \(.pending_uuid)" else ", nothing pending" end)'
}

proof_webdav() {
  say "webdav [automatic: update_policy=auto]"
  local s port mnt label out tmp
  s=$(api "$SBS_URL/vnfs_servers/${WEBDAV_SERVER}" 2>/dev/null) || { echo "  no server"; return; }
  port=$(jq -r .port <<<"$s")
  mnt="$AGENTS/webdav/.claude/skills/$SKILL"
  if mountpoint -q "$mnt"; then
    echo "  reading the rclone mount $mnt"
    label=$(label_in <"$mnt/SKILL.md")
    out=$(cd "$mnt" && python3 "scripts/${TOOL}.py" 2>&1 || true)
  else
    echo "  not mounted; reading http://localhost:${port}/${SKILL}/ directly"
    tmp=$(mktemp -d)
    curl -fsS "http://localhost:${port}/${SKILL}/SKILL.md" -o "$tmp/SKILL.md"
    curl -fsS "http://localhost:${port}/${SKILL}/scripts/${TOOL}.py" -o "$tmp/${TOOL}.py"
    label=$(label_in <"$tmp/SKILL.md")
    out=$(python3 "$tmp/${TOOL}.py" 2>&1 || true)
    rm -rf "$tmp"
  fi
  local marker
  marker=$(curl -fsS "http://localhost:${port}/.sbs-version.json" | jq -r '.skill_uuid')
  echo "  installed: $label ($(uuid_of "$label")); the export's .sbs-version.json says $marker ($(label_of "$marker"))"
  echo "  used:      python3 scripts/${TOOL}.py -> $out"
  server_state vnfs "$WEBDAV_SERVER"
  echo "  $(verdict "$label" "$out")"
}

proof_vmcp() {
  say "vmcp   [approve in GUI: update_policy=notify]"
  local s port served lines out
  s=$(api "$SBS_URL/vmcp_servers/${VMCP_SERVER}" 2>/dev/null) || { echo "  no server"; return; }
  port=$(jq -r .port <<<"$s")
  served=$(jq -r .served_uuid <<<"$s")
  lines=$("$VENV_PY" "$(dirname "$0")/vmcp_probe.py" "http://localhost:${port}/sse" "$TOOL" 2>&1 || true)
  out=$(sed -n 's/^call: //p' <<<"$lines")
  echo "  installed: $(label_of "$served") ($served), MCP endpoint http://localhost:${port}/sse"
  echo "  used:      MCP $(grep '^tools:' <<<"$lines"); tools/call ${TOOL} -> $out"
  server_state vmcp "$VMCP_SERVER"
  echo "  $(verdict "$(label_of "$served")" "$out")"
}

latest=$(api "$SBS_URL/skills/${SKILL}" 2>/dev/null | jq -r .uuid) || die "the store has no skill ${SKILL}; run 02-publish.sh 1"
say "Store: latest ${SKILL} is $(label_of "$latest") ($latest)"

case "${1:-all}" in
  npx) proof_npx ;; cli) proof_cli ;; webdav) proof_webdav ;; vmcp) proof_vmcp ;;
  all) proof_npx; proof_cli; proof_webdav; proof_vmcp ;;
  *) die "usage: $0 [npx|cli|webdav|vmcp|all]" ;;
esac
