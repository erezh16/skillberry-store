#!/usr/bin/env bash
# Approve the vMCP server's pending update WITHOUT the GUI, through the sbs CLI.
# The GUI's "Apply update" button does the same; the walkthrough uses the GUI.
set -euo pipefail
source "$(dirname "$0")/env.sh"
[ -x "$CHECK_DIR/bin/sbs" ] || die "no sbs CLI yet; run 03-install.sh cli"
say "sbs apply-vmcp-server-update ${VMCP_SERVER}"
sbs_cli apply-vmcp-server-update "$VMCP_SERVER"; echo
