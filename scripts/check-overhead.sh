#!/bin/sh
# Runs the built app for a few minutes and checks it against its own limits (Sources/CoolHeadCore/Overhead.swift) with
# the panel closed, from launch, so its first look counts; then measures it with the panel open and Whimsy on, its
# busiest drawing, and prints those figures, which have no limit yet. CI only: it writes Cool Head's settings and puts it
# in the menu bar, which on a person's Mac would change their own Cool Head. Needs .build/release/coolhead and
# build/Cool Head.app (swift build -c release, scripts/build-app.sh).
#   scripts/check-overhead.sh [seconds closed] [seconds open]
set -eu
if [ -z "${CI:-}" ]; then
  echo "This runs only on CI: it writes Cool Head's settings and shows it in the menu bar." >&2
  exit 2
fi
APP="build/Cool Head.app"
ID=io.github.thephildiamond.coolhead
CLOSED=${1:-180}
OPEN=${2:-90}
APPPID=""
# asks the app to quit, and after 5 seconds makes it, so a stuck app can't hold the job
stop() {
  [ -n "$APPPID" ] || return 0
  kill "$APPPID" 2>/dev/null || true
  i=0
  while kill -0 "$APPPID" 2>/dev/null && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
  kill -9 "$APPPID" 2>/dev/null || true
  wait "$APPPID" 2>/dev/null || true
}
trap stop EXIT

# Starts the app's own program with these settings, as someone who has seen the welcome and this version's news, so
# nothing opens by itself. Its process is the app from its first moment, so the watch starts at once, launch included.
launch() {
  defaults write "$ID" welcomed -bool true
  defaults write "$ID" lastSeenVersion "$(cat VERSION)"
  env "$@" "$APP/Contents/MacOS/Cool Head" >/dev/null 2>&1 &
  APPPID=$!
  sleep 1
  kill -0 "$APPPID" 2>/dev/null || { echo "Cool Head did not start." >&2; exit 1; }
}

status=0
echo "== The panel closed, from launch, for $CLOSED seconds"
launch
# what the watch will see: the app's windows on screen a few seconds in, each said to count as open or not
(sleep 5; echo "Windows at 5 seconds:"; .build/release/coolhead overhead --app "$APP" --windows) &
.build/release/coolhead overhead --app "$APP" --for "$CLOSED" --check || status=$?
stop; APPPID=""; sleep 2

echo "== The panel open with Whimsy on, for $OPEN seconds (no limit yet)"
defaults write "$ID" whimsy -bool true
launch COOLHEAD_OPEN_PANEL=1
(sleep 5; echo "Windows at 5 seconds:"; .build/release/coolhead overhead --app "$APP" --windows) &
# its figures only count if the panel really opened, which the watch sees as a window of Cool Head's on screen
out=$(.build/release/coolhead overhead --app "$APP" --for "$OPEN" || true)
echo "$out"
case "$out" in
  *"with a window open"*) ;;
  *) echo "The panel did not open, so these are not the panel's figures." >&2; status=1 ;;
esac
exit "$status"
