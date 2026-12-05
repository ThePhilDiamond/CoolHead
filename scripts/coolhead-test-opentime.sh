#!/bin/sh
# Temporary (not for merging): times the panel's opening with its content taken out of its window while closed (#206)
# and kept in it (as before #206, COOLHEAD_KEEP_IN_WINDOW=1), on the same Mac, interleaved. Each launch opens the
# panel at 1.5 s, closes it at 4.5 s, opens it again at 24.5 s, after samples arrive while it is closed, and closes it
# at 27.5 s. CI only, as scripts/check-overhead.sh.
set -eu
[ -n "${CI:-}" ] || { echo "CI only." >&2; exit 2; }
APP="build/Cool Head.app"
ID=io.github.thephildiamond.coolhead
ERR=$(mktemp)
defaults write "$ID" welcomed -bool true
defaults write "$ID" lastSeenVersion "$(cat VERSION)"
run() {   # $1 whimsy true/false, $2 keep 0/1, $3 round
  defaults write "$ID" whimsy -bool "$1"
  : > "$ERR"
  env COOLHEAD_OPEN_PANEL=times COOLHEAD_KEEP_IN_WINDOW="$2" "$APP/Contents/MacOS/Cool Head" >/dev/null 2>>"$ERR" &
  pid=$!
  sleep 29
  kill "$pid" 2>/dev/null || true; sleep 1; kill -9 "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true
  if [ "$2" = 1 ]; then way="kept in (before)"; else way="taken out (after)"; fi
  ready=$(grep "was ready" "$ERR" | sed 's/.* in \([0-9.]*\) ms/\1/' | tr '\n' ' ')
  shown=$(grep "was shown" "$ERR" | sed 's/.* in \([0-9.]*\) ms/\1/' | tr '\n' ' ')
  echo "round $3, whimsy $1, $way: ready [first, reopen] ms: $ready| shown ms: $shown"
  sleep 2
}
for round in 1 2 3 4; do
  for w in false true; do
    # alternate which goes first, so neither always meets a warmer Mac
    if [ $((round % 2)) = 1 ]; then run "$w" 0 "$round"; run "$w" 1 "$round"; else run "$w" 1 "$round"; run "$w" 0 "$round"; fi
  done
done
