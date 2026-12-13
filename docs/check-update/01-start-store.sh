#!/usr/bin/env bash
# Start a FRESH store (empty data directory) in the background.
# Stop it with 99-cleanup.sh. Log: $CHECK_DIR/store.log
set -euo pipefail
source "$(dirname "$0")/env.sh"

[ -x "$REPO/.venv/bin/sbs-srv" ] || die "no $REPO/.venv/bin/sbs-srv; run 00-setup-fedora.sh first"
if curl -fs "$SBS_URL/health" >/dev/null 2>&1; then
  die "something already answers on $SBS_URL. Stop it (99-cleanup.sh) or pick another port: SBS_PORT=8100 $0"
fi

mkdir -p "$CHECK_DIR"
rm -rf "$CHECK_DIR/store"   # fresh store every time

say "Starting the store on $SBS_URL (data in $CHECK_DIR/store)"
(
  cd "$REPO"
  # EXECUTE_PYTHON_LOCALLY: run tools without Docker (the vMCP tool call needs it).
  # SBS_PUBLIC_URL: baked into the downloaded sbs CLI and the npx install command.
  # SBS_FOLLOW_RECONCILE_INTERVAL: the safety-net sweep; events refresh at once anyway.
  SBS_PORT="$SBS_PORT" \
  SBS_BASE_DIR="$CHECK_DIR/store" \
  SBS_PUBLIC_URL="$SBS_URL" \
  EXECUTE_PYTHON_LOCALLY=true \
  OBSERVABILITY=false \
  SBS_FOLLOW_RECONCILE_INTERVAL=10 \
  nohup "$REPO/.venv/bin/sbs-srv" >"$CHECK_DIR/store.log" 2>&1 &
  echo $! >"$CHECK_DIR/store.pid"
)

for _ in $(seq 90); do
  if curl -fs "$SBS_URL/health/ready" >/dev/null 2>&1; then
    say "Store is ready"
    echo "GUI:  $SBS_URL/ui/"
    echo "Next: $(dirname "$0")/02-publish.sh 1"
    exit 0
  fi
  kill -0 "$(cat "$CHECK_DIR/store.pid")" 2>/dev/null || { tail -20 "$CHECK_DIR/store.log"; die "the store exited"; }
  sleep 2
done
tail -20 "$CHECK_DIR/store.log"
die "the store did not become ready in 3 minutes"
