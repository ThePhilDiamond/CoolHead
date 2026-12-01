#!/bin/sh
# Screenshots the popup from dev/preview.html with made-up data, in light and dark, using headless Google Chrome on
# its own data folder (never your own Chrome profile).
#   dev/render-previews.sh <output folder> <scratch folder for Chrome's data>
# --allow-file-access-from-files lets the preview's modules load from file:// in this throwaway profile only.
set -eu
OUT="$1"
DATA="$2/chrome-data"
CHROME="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
HERE="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$OUT" "$DATA"
shot() { # name screen theme [scroll: pixels, end, or a part's id, as dev/preview.js reads it]
  "$CHROME" --headless=new --user-data-dir="$DATA" --no-first-run --no-default-browser-check --hide-scrollbars \
    --allow-file-access-from-files --force-device-scale-factor=2 --window-size=360,600 --virtual-time-budget=3000 \
    --screenshot="$OUT/$1.png" "file://$HERE/preview.html?screen=$2&theme=$3${4:+&scroll=$4}" 2>/dev/null || true
  # Chrome can exit with an error after a good screenshot, so the file decides
  [ -s "$OUT/$1.png" ] || { echo "No render for $1" >&2; exit 1; }
}
for theme in light dark; do
  shot "home-$theme" home "$theme"
  shot "start-session-$theme" start "$theme"
  shot "protected-$theme" held "$theme"
  shot "suggestions-$theme" suggestions "$theme"
  shot "merge-$theme" merge "$theme"
done
shot "slept-light" slept light
shot "slept-none-light" slept-none light
shot "merged-dark" merged dark
shot "held-asks-once-light" confirm light
shot "session-ending-light" ending light
shot "session-running-dark" session dark
shot "alone-dark" alone dark
shot "settings-light" settings light
shot "protected-extensions-light" protected-ext light
shot "protected-extensions-dark" protected-ext dark
shot "settings-dark" settings dark
shot "migrate-light" migrate light
shot "saved-windows-light" windows light
shot "saved-windows-dark" windows dark
# the save dialog, which Command-Shift-Y opens directly, and the store image's render
shot "save-window-light" windows-dialog light
shot "save-window-dark" windows-dialog dark
shot "save-window-risky-light" windows-dialog-risky light
shot "save-window-failed-dark" windows-dialog-failed dark
shot "save-window-saving-light" windows-dialog-saving light
shot "save-window-saved-dark" windows-dialog-saved dark
# the reload card for tabs open for days, store screenshot 1
shot "days-light" days light
ls "$OUT"
