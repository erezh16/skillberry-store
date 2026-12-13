#!/usr/bin/env bash
# The npx agent's manual update: `npx skills update`, run in the agent's project.
# It re-reads the store's index and re-downloads the skills whose content changed.
set -euo pipefail
source "$(dirname "$0")/env.sh"
need npx
[ -d "$AGENTS/npx" ] || die "no npx agent yet; run 03-install.sh npx"
say "npx skills update  (in $AGENTS/npx)"
cd "$AGENTS/npx" && npx -y skills update
