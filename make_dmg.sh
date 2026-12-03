#!/bin/sh
# Builds EasyCleaner.app and packages release artifacts in build/:
#   - build/EasyCleaner-<version>.dmg
#   - build/EasyCleaner-<version>.zip
#   - build/SHA256SUMS.txt
#
# Optional code signing & Apple notarization:
#   SIGN_IDENTITY="Developer ID Application: Name (TEAMID)"
#   Either:
#     NOTARY_PROFILE=<profile>  (local keychain profile from `xcrun notarytool store-credentials`)
#   Or (CI / GitHub Secrets):
#     APPLE_ID=<email> APPLE_TEAM_ID=<TEAMID> APPLE_APP_PASSWORD=<app-specific-password>
set -e
cd "$(dirname "$0")"

[ "${SKIP_BUILD:-0}" = "1" ] || ./build_app.sh

APP=build/EasyCleaner.app
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
DMG="build/EasyCleaner-$VERSION.dmg"
ZIP="build/EasyCleaner-$VERSION.zip"
SUMS="build/SHA256SUMS.txt"

ICON="$APP/Contents/Resources/AppIcon.icns"

WORK=$(mktemp -d)
STAGE="$WORK/stage" RW="$WORK/rw.dmg" MNT="$WORK/mnt"
trap 'hdiutil detach -quiet "$MNT" 2>/dev/null || hdiutil detach -force -quiet "$MNT" 2>/dev/null || true; rm -rf "$WORK"' EXIT
mkdir "$STAGE" "$MNT"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cp "$ICON" "$STAGE/.VolumeIcon.icns"

# hdiutil drops the source folder's custom-icon flag, so set it on the mounted volume before compressing.
hdiutil create -volname EasyCleaner -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov "$RW"
hdiutil attach -nobrowse -noautoopen -mountpoint "$MNT" "$RW"
mdutil -i off "$MNT" >/dev/null 2>&1 || true
xcrun SetFile -a C "$MNT" 2>/dev/null || SetFile -a C "$MNT" 2>/dev/null || true
sync
hdiutil detach "$MNT" || hdiutil detach -force "$MNT"
rm -f "$DMG" "$ZIP" "$SUMS"
hdiutil convert "$RW" -format UDZO -o "$DMG"

if [ -n "$SIGN_IDENTITY" ] && [ "$SIGN_IDENTITY" != "-" ]; then
    codesign --force --sign "$SIGN_IDENTITY" --timestamp "$DMG"
    if [ -n "$NOTARY_PROFILE" ]; then
        xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
        xcrun stapler staple "$DMG"
        xcrun stapler staple "$APP"
    elif [ -n "$APPLE_ID" ] && [ -n "$APPLE_TEAM_ID" ] && [ -n "$APPLE_APP_PASSWORD" ]; then
        xcrun notarytool submit "$DMG" \
            --apple-id "$APPLE_ID" \
            --team-id "$APPLE_TEAM_ID" \
            --password "$APPLE_APP_PASSWORD" \
            --wait
        xcrun stapler staple "$DMG"
        xcrun stapler staple "$APP"
    fi
fi

# Package the .app bundle into a macOS-friendly .zip preserving resource forks and signatures.
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"

# Icon of the .dmg file itself in Finder (best-effort; skipped cleanly on headless CI runners).
osascript -l JavaScript - "$PWD/$ICON" "$PWD/$DMG" <<'JS' >/dev/null 2>&1 || true
ObjC.import('AppKit')
function run(argv) {
    $.NSWorkspace.sharedWorkspace.setIconForFileOptions($.NSImage.alloc.initWithContentsOfFile(argv[0]), argv[1], 0)
}
JS

(
    cd build
    shasum -a 256 "EasyCleaner-$VERSION.dmg" "EasyCleaner-$VERSION.zip" > SHA256SUMS.txt
)

echo "Built release artifacts:"
echo "  - $DMG"
echo "  - $ZIP"
echo "  - $SUMS"
