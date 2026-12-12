#!/bin/sh
# Checks that the app's addresses and update key live only in the edition (Sources/CoolHeadCore/Edition.swift), so
# every link and the updater follow the edition the app started as. The selftest checks the edition's own values and
# the report links; this catches an address or the key written back into code the selftest can't reach (About,
# What's new, the updater).
set -e
cd "$(dirname "$0")/.."
found=$(grep -rnE 'github\.com/ThePhilDiamond/(CoolHead|SnowSquirrel)|api\.github\.com/repos/ThePhilDiamond|SGry6\+624YcbH' Sources \
  | grep -v '^Sources/CoolHeadCore/Edition\.swift:' | grep -v '^Sources/CoolHeadCore/Fixtures+Edition\.swift:' || true)
if [ -n "$found" ]; then
  echo "Edition check failed: these lines write an address or the update key that belongs in Edition.swift; read it from Edition.current instead:"
  echo "$found"
  exit 1
fi
echo "Edition: the app's addresses and update key are only in Edition.swift."
