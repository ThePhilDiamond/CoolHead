#!/bin/sh
# One-off measurement, CI only: the panel open for 5 minutes with Whimsy on and off, in the order on, off, off, on so a
# slow runner does not favor one. Needs .build/release/coolhead and build/Cool Head.app. Not for a person's Mac.
set -eu
[ -n "${CI:-}" ] || { echo "CI only." >&2; exit 2; }
APP="build/Cool Head.app"
ID=io.github.thephildiamond.coolhead
SECS=${1:-300}
APPPID=""
ERR=$(mktemp)
stop() {
  [ -n "$APPPID" ] || return 0
  kill "$APPPID" 2>/dev/null || true
  i=0
  while kill -0 "$APPPID" 2>/dev/null && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
  kill -9 "$APPPID" 2>/dev/null || true
  wait "$APPPID" 2>/dev/null || true
}
trap stop EXIT
for w in true false false true; do
  echo "== Panel open, Whimsy $w, $SECS seconds"
  defaults write "$ID" welcomed -bool true
  defaults write "$ID" lastSeenVersion "$(cat VERSION)"
  defaults write "$ID" whimsy -bool "$w"
  echo "whimsy setting read back: $(defaults read "$ID" whimsy)"
  : > "$ERR"
  env COOLHEAD_OPEN_PANEL=1 "$APP/Contents/MacOS/Cool Head" >/dev/null 2>>"$ERR" &
  APPPID=$!
  sleep 6
  .build/release/coolhead overhead --app "$APP" --windows || true
  .build/release/coolhead overhead --app "$APP" --for "$SECS" || true
  grep "the panel was ready" "$ERR" || true
  stop; APPPID=""; sleep 2
done
