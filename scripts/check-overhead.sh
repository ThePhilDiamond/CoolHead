#!/bin/sh
# Runs the built app for a few minutes and checks it against its own limits (Sources/CoolHeadCore/Overhead.swift) with
# the panel closed, from launch, so its first look counts; then measures it with the panel open and Whimsy on, its
# busiest drawing, and with the panel closed after a brief open, its content out of the window, and prints those
# figures, which have no limit yet, and how long the panel took to open with its content in the window and put back. CI
# only: it writes Cool Head's settings and puts it in the menu bar, which on a person's Mac would change their own Cool
# Head. Needs .build/release/coolhead and build/Cool Head.app (swift build -c release, scripts/build-app.sh).
#   scripts/check-overhead.sh [seconds closed] [seconds open] [seconds closed after a brief open, at most 90]
set -eu
if [ -z "${CI:-}" ]; then
  echo "This runs only on CI: it writes Cool Head's settings and shows it in the menu bar." >&2
  exit 2
fi
APP="build/Cool Head.app"
ID=io.github.thephildiamond.coolhead
CLOSED=${1:-180}
OPEN=${2:-90}
BRIEF=${3:-90}
# the app opens the panel again at 125, 135, and 145 seconds (COOLHEAD_OPEN_PANEL=brief), after the watch
[ "$BRIEF" -le 90 ] || { echo "The watch after a brief open is at most 90 seconds, to end before the panel opens again." >&2; exit 2; }
APPPID=""
# what the app writes to stderr, for the time the panel took to be ready (MenuPanel.show)
ERR=$(mktemp)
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
  env "$@" "$APP/Contents/MacOS/Cool Head" >/dev/null 2>>"$ERR" &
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
grep "the panel was ready" "$ERR" || true
stop; APPPID=""; sleep 2
echo "== The panel opened for 10 seconds, then closed, its content out of the window 5 seconds later, for $BRIEF seconds after, Whimsy on (no limit yet)"
: > "$ERR"
launch COOLHEAD_OPEN_PANEL=brief COOLHEAD_TAKE_OUT_AFTER=5
# open a few seconds in, and closed before the watch starts, so these are the closed panel's figures after an open,
# beside the first figure, from a panel never opened
sleep 5
w=$(.build/release/coolhead overhead --app "$APP" --windows || true); echo "Windows at 6 seconds:"; echo "$w"
case "$w" in *"counts as open"*) ;; *) echo "The panel did not open, so these are not figures after an open." >&2; status=1 ;; esac
sleep 14
w=$(.build/release/coolhead overhead --app "$APP" --windows || true); echo "Windows at 20 seconds:"; echo "$w"
case "$w" in *"counts as open"*) echo "The panel did not close, so these are not the closed panel's figures." >&2; status=1 ;; esac
.build/release/coolhead overhead --app "$APP" --for "$BRIEF" || true
# the panel opens again only after the watch, or these figures would include an open panel
[ "$(grep -c "the panel was ready" "$ERR")" -le 1 ] \
  || { echo "The panel opened again during the watch, so these are not the closed panel's figures alone." >&2; status=1; }
# then it opens three more times with its content out: by a press held 0.1 seconds and by a tap of 5 ms on the icon, each
# of which should put the content back at the press, and with no press (from the menu's Settings), which puts it back
# as it opens
i=0
while [ "$(grep -c "the panel was ready" "$ERR")" -lt 4 ] && [ "$i" -lt 60 ]; do sleep 1; i=$((i + 1)); done
echo "How long the panel took to open, the first at launch, then by a press, a tap, and with no press (the target is 150 ms):"
grep "the panel was ready" "$ERR" || true
for n in 2 3; do
  grep "the panel was ready" "$ERR" | sed -n "${n}p" | grep -q "put back at the press" \
    || { echo "A press on the icon did not put the panel's content back before the click opened it." >&2; status=1; }
done
grep "the panel was ready" "$ERR" | sed -n 4p | grep -q "put back as it opened" \
  || { echo "The panel did not open again with its content out of the window." >&2; status=1; }
exit "$status"
