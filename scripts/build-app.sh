#!/bin/zsh
# Builds Keyveil.app (release, Apple silicon only, ad-hoc signed, no keychain involved).
# Usage: scripts/build-app.sh            local build → build/Keyveil.app (keeps the Accessibility permission)
#        scripts/build-app.sh --publish  build to distribute → build/publish/Keyveil.app
#                                        (see the signature notes below; scripts/make-dmg.sh uses it)
set -euo pipefail

# Version shown to people (CFBundleShortVersionString) and build number (CFBundleVersion):
# raise both for every published release.
VERSION="1.0.1"
BUILD="2"

cd "$(dirname "$0")/.."
PUBLISH=false
[[ "${1:-}" == "--publish" ]] && PUBLISH=true

# Apple silicon only: the site says so, and brightness control was never tried on Intel Macs.
swift build -c release --arch arm64

if $PUBLISH; then APP="build/publish/Keyveil.app"; else APP="build/Keyveil.app"; fi
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --arch arm64 --show-bin-path)/Keyveil" "$APP/Contents/MacOS/Keyveil"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"   # made by scripts/make-icon.sh
# Localizations: English (development language) and Italian
cp -R Resources/en.lproj Resources/it.lproj "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Keyveil</string>
    <key>CFBundleDisplayName</key><string>Keyveil</string>
    <key>CFBundleIdentifier</key><string>app.keyveil.Keyveil</string>
    <key>CFBundleExecutable</key><string>Keyveil</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleVersion</key><string>${BUILD}</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key><array><string>en</string><string>it</string></array>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>NSHumanReadableCopyright</key><string>© 2026 Keyveil. GPL-3.0 License.</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>CFBundleIconFile</key><string>AppIcon</string>
</dict>
</plist>
PLIST

# Ad-hoc signature, always with the hardened runtime (`--options runtime`): macOS then refuses
# to load injected libraries (DYLD_INSERT_LIBRARIES and similar), so no other code can run
# inside Keyveil and borrow its Accessibility permission. System frameworks, including the
# private ones Keyveil opens for brightness, are signed by Apple and still load.
#
# Designated requirement (what macOS uses to recognise "the same app" for the permission):
# - local build (default): based only on the bundle id, so every rebuild keeps the
#   Accessibility permission. Fine on this Mac, unsafe to distribute: any app claiming the
#   same id would inherit the permission.
# - `--publish`: the standard ad-hoc requirement, tied to this exact binary. No other app can
#   inherit the permission; people re-enable it after each update.
if $PUBLISH; then
    codesign --force --sign - --options runtime "$APP"
    echo "Signed for publishing (requirement tied to this binary)"
else
    codesign --force --sign - --options runtime \
        --requirements '=designated => identifier "app.keyveil.Keyveil"' \
        "$APP"
fi
echo "Built $APP"
