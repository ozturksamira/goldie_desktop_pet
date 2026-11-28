#!/bin/bash
# Builds Goldie.app next to this script and launches it.
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v swiftc >/dev/null 2>&1; then
  echo "Swift isn't installed yet. Run:  xcode-select --install"
  echo "then run this script again."
  exit 1
fi

APP="Goldie.app"
pkill -x Goldie 2>/dev/null || true
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "Building Goldie…"
swiftc -O -swift-version 5 Sources/main.swift -o "$APP/Contents/MacOS/Goldie"
cp Assets/*.png "$APP/Contents/Resources/"
cp Info.plist "$APP/Contents/"
codesign --force --sign - "$APP" >/dev/null 2>&1 || true

echo "Done! Launching $APP (look for her portrait in the menu bar)."
open "$APP"
