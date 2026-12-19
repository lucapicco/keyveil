#!/bin/zsh
# Builds the app to distribute and packs it into build/Keyveil.dmg, ready for a GitHub Release.
# The name never changes (no version in it): the site downloads
# https://github.com/<user>/<repo>/releases/latest/download/Keyveil.dmg
# Prints the SHA-256 to publish next to the file.
set -euo pipefail

cd "$(dirname "$0")/.."
./scripts/build-app.sh --publish

DMG="build/Keyveil.dmg"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

# What people see when they open the DMG: the app, a shortcut to Applications to drag it onto
# and a short read-me with the install steps (Italian and English)
cp -R build/publish/Keyveil.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cp "scripts/dmg/Leggimi – Read Me.txt" "$STAGE/"

rm -f "$DMG"
hdiutil create -volname "Keyveil" -srcfolder "$STAGE" -format UDZO -fs HFS+ -ov "$DMG" >/dev/null
hdiutil verify "$DMG" >/dev/null

# The publish build is only material for the DMG: remove it, so Spotlight and Launchpad keep
# showing a single Keyveil (the local build) and nobody opens it by mistake
VERSION_PLIST="$(mktemp)"; cp build/publish/Keyveil.app/Contents/Info.plist "$VERSION_PLIST"
rm -rf build/publish

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$VERSION_PLIST")"; rm -f "$VERSION_PLIST"
echo "Built $DMG (Keyveil $VERSION, $(du -h "$DMG" | cut -f1 | tr -d ' '))"
echo "SHA-256: $(shasum -a 256 "$DMG" | cut -d' ' -f1)"
