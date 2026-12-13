#!/usr/bin/env bash
# Publish version N of the "update-check" skill:  ./02-publish.sh 1   then later  ./02-publish.sh 2
#
# Each version is a NEW version in the store (same name, new UUID), made of:
#   - a new version of the tool sbs_check_version, which returns "update-check vN";
#     run as a script (scripts/sbs_check_version.py) it prints the same;
#   - a new version of the skill, whose description says "VERSION vN" and which
#     references that tool. It is opted in to npx publishing.
# The skill's latest version (HEAD) is what every follower and every by-name read gets.
set -euo pipefail
source "$(dirname "$0")/env.sh"
need jq

N="${1:-}"
[[ "$N" =~ ^[0-9]+$ ]] || die "usage: $0 <version number>, e.g. $0 1"
LABEL="v$N"

read -r -d '' CODE <<EOF || true
def ${TOOL}() -> str:
    """Report which version of the ${SKILL} skill is installed.

    Returns:
        str: The installed version label.
    """
    return "${SKILL} ${LABEL}"


if __name__ == "__main__":
    print(${TOOL}())
EOF

say "Publishing ${SKILL} ${LABEL}"
TOOL_UUID=$(jq -n --arg c "$CODE" --arg m "${TOOL}.py" '{code: $c, module_name: $m}' \
  | api -X POST "$SBS_URL/tools/add_code" -H 'content-type: application/json' -d @- | jq -r .uuid)
echo "tool  ${TOOL} ${LABEL}: ${TOOL_UUID}"

DESC="Update-channel check skill, VERSION ${LABEL}. To use it, run: python3 scripts/${TOOL}.py  (it prints the installed version)."
SKILL_UUID=$(api -G -X POST "$SBS_URL/skills/" \
  --data-urlencode "name=${SKILL}" \
  --data-urlencode "description=${DESC}" \
  --data-urlencode "tool_uuids=${TOOL_UUID}" \
  --data-urlencode "npx_publish=true" \
  --data-urlencode "state=approved" | jq -r .uuid)
echo "skill ${SKILL} ${LABEL}: ${SKILL_UUID}"

mkdir -p "$CHECK_DIR"
printf '%s\t%s\n' "$LABEL" "$SKILL_UUID" >>"$VERSIONS"
say "The store's latest ${SKILL} is now ${LABEL} (${SKILL_UUID})"
