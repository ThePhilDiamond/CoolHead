#!/bin/sh
# Temporary, never merged: profiles the built app on CI with its panel closed, to see where its idle CPU goes. Runs it as
# someone who has seen the welcome and this version's news, waits out its first look, then reads its main thread's CPU
# time against the whole process's over 2 minutes, and samples every thread's stacks for 60 seconds. CI only: it writes
# Cool Head's settings and shows it in the menu bar. Needs build/Cool Head.app (scripts/build-app.sh).
set -eu
if [ -z "${CI:-}" ]; then
  echo "This runs only on CI: it writes Cool Head's settings and shows it in the menu bar." >&2
  exit 2
fi
APP="build/Cool Head.app"
ID=io.github.thephildiamond.coolhead
OUT=build/idle-profile
mkdir -p "$OUT"
defaults write "$ID" welcomed -bool true
defaults write "$ID" lastSeenVersion "$(cat VERSION)"
"$APP/Contents/MacOS/Cool Head" >/dev/null 2>&1 &
APPPID=$!
trap 'kill "$APPPID" 2>/dev/null || true; sleep 3; kill -9 "$APPPID" 2>/dev/null || true' EXIT
sleep 60
kill -0 "$APPPID" || { echo "Cool Head did not keep running." >&2; exit 1; }

# a time as ps prints it (12:34.56 or 1:02:03.45), in seconds
secs() { awk -F: '{ if (NF == 3) print $1 * 3600 + $2 * 60 + $3; else print $1 * 60 + $2 }'; }
# the main thread is ps -M's first row for the process: its system and user times are the two m:ss.ss columns
main_time() {
  ps -M -p "$APPPID" | sed -n 2p | awk '{ n = 0; for (i = 1; i <= NF; i++) if ($i ~ /^[0-9]+:[0-9][0-9]\.[0-9]+$/) { split($i, p, ":"); n += p[1] * 60 + p[2] } print n }'
}
all_time() { ps -o time= -p "$APPPID" | tr -d ' ' | secs; }
ps -M -p "$APPPID" > "$OUT/threads-before.txt"
m0=$(main_time); a0=$(all_time)
sleep 120
ps -M -p "$APPPID" > "$OUT/threads-after.txt"
m1=$(main_time); a1=$(all_time)
echo "== 2 minutes with the panel closed, after the first look"
awk -v m0="$m0" -v m1="$m1" -v a0="$a0" -v a1="$a1" 'BEGIN {
  printf "whole process: %.2f CPU s (%.2f%% of one core)\n", a1 - a0, (a1 - a0) / 120 * 100
  printf "main thread:   %.2f CPU s (%.2f%% of one core)\n", m1 - m0, (m1 - m0) / 120 * 100
  printf "other threads: %.2f CPU s\n", (a1 - a0) - (m1 - m0) }'
echo "== threads, before and after"
cat "$OUT/threads-before.txt" "$OUT/threads-after.txt"

echo "== sample, 60 seconds"
sudo sample "$APPPID" 60 1 -mayDie -file "$OUT/sample.txt" >/dev/null 2>&1 || echo "sample failed: $?"
[ -f "$OUT/sample.txt" ] && sudo chmod a+r "$OUT/sample.txt" && sed -n '/^Call graph:/,/^Total number in stack/p' "$OUT/sample.txt" | head -800
exit 0
