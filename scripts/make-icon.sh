#!/bin/zsh
# Renders the app icon (drawn in Sources/Keyveil/AppIconArt.swift) into Resources/AppIcon.icns.
# Run after changing the icon drawing; build-app.sh only copies the result.
set -euo pipefail

cd "$(dirname "$0")/.."
swift build
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
KEYVEIL_ICONSET_DIR="$WORK/AppIcon.iconset" .build/debug/Keyveil
mkdir -p Resources
iconutil --convert icns --output Resources/AppIcon.icns "$WORK/AppIcon.iconset"
echo "Wrote Resources/AppIcon.icns"
