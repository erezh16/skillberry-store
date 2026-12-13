#!/usr/bin/env bash
# Unmount the WebDAV mount and stop the store.  ./99-cleanup.sh --all  also deletes $CHECK_DIR.
set -euo pipefail
source "$(dirname "$0")/env.sh"

mnt="$AGENTS/webdav/.claude/skills/$SKILL"
if mountpoint -q "$mnt" 2>/dev/null; then
  say "Unmounting $mnt"
  fusermount3 -u "$mnt" || fusermount -u "$mnt" || true
fi

if [ -f "$CHECK_DIR/store.pid" ]; then
  pid=$(cat "$CHECK_DIR/store.pid")
  if kill -0 "$pid" 2>/dev/null; then
    say "Stopping the store (pid $pid)"
    kill "$pid"
    for _ in $(seq 20); do kill -0 "$pid" 2>/dev/null || break; sleep 0.5; done
    kill -9 "$pid" 2>/dev/null || true
  fi
  rm -f "$CHECK_DIR/store.pid"
fi

if [ "${1:-}" = "--all" ]; then
  say "Deleting $CHECK_DIR"
  rm -rf "$CHECK_DIR"
fi
