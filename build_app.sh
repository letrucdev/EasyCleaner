#!/bin/sh
# Builds EasyCleaner with SwiftPM and wraps it into a signed universal (arm64 + x86_64) .app bundle.
# Environment variables:
#   VERSION        Marketing version (CFBundleShortVersionString); defaults to ./VERSION or 1.0.0
#   BUILD_NUMBER   Build version (CFBundleVersion); defaults to 1
#   ARCHS          SwiftPM arch flags; defaults to "--arch arm64 --arch x86_64"
#   SIGN_IDENTITY  "Developer ID Application: ..." identity to sign for distribution, or "-" (ad-hoc)
set -e
cd "$(dirname "$0")"
if [ -n "${SDKROOT:-}" ] && [ ! -d "$SDKROOT" ]; then
    unset SDKROOT
fi

DEFAULT_VERSION="1.0.0"
if [ -f VERSION ]; then
    FILE_VER=$(tr -d '[:space:]' < VERSION)
    [ -n "$FILE_VER" ] && DEFAULT_VERSION="$FILE_VER"
fi
VERSION=${VERSION:-$DEFAULT_VERSION}
BUILD_NUMBER=${BUILD_NUMBER:-1}
ARCHS=${ARCHS:---arch arm64 --arch x86_64}

swift build -c release $ARCHS
APP=build/EasyCleaner.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
BIN="$APP/Contents/MacOS/EasyCleaner"
cp "$(swift build -c release $ARCHS --show-bin-path)/EasyCleaner" "$BIN"

# SwiftPM's default build engine records the deployment target as the SDK version (14.0), so
# macOS 26+ runs the app in compatibility mode without Liquid Glass. Record the SDK actually used.
MINOS=$(vtool -show-build "$BIN" | awk '/minos/ { print $2; exit }' || true)
SDKVER=$(xcrun --sdk macosx --show-sdk-version 2>/dev/null || true)
if [ -n "$MINOS" ] && [ -n "$SDKVER" ]; then
    vtool -set-build-version macos "$MINOS" "$SDKVER" -replace -output "$BIN.tmp" "$BIN"
    mv "$BIN.tmp" "$BIN"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>EasyCleaner</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleIdentifier</key><string>com.letrucdev.easycleaner</string>
    <key>CFBundleName</key><string>EasyCleaner</string>
    <key>CFBundleDisplayName</key><string>EasyCleaner</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleVersion</key><string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSAppleEventsUsageDescription</key>
    <string>EasyCleaner uses System Events to list and remove your login items.</string>
</dict>
</plist>
PLIST

# App icon (regenerate the sources with `swift -O Icon/make_icon.swift`). Xcode 26's actool compiles
# the Icon Composer document into Assets.car, which macOS 26+ renders as Liquid Glass with its dark,
# clear and tinted variants. Without Xcode 26+, or when actool emits no .icns, use the pre-rendered one.
RES="$APP/Contents/Resources"
PARTIAL_PLIST=$(mktemp)
if xcrun --find actool >/dev/null 2>&1 && xcrun actool Icon/AppIcon.icon --compile "$RES" \
        --platform macosx --target-device mac --app-icon AppIcon --minimum-deployment-target "${MINOS:-14.0}" \
        --output-partial-info-plist "$PARTIAL_PLIST" --output-format human-readable-text --errors 2>/dev/null; then
    /usr/libexec/PlistBuddy -c "Add :CFBundleIconName string AppIcon" "$APP/Contents/Info.plist" 2>/dev/null || true
fi
rm -f "$PARTIAL_PLIST"
[ -f "$RES/AppIcon.icns" ] || cp Icon/AppIcon.icns "$RES/AppIcon.icns"

SIGN_IDENTITY=${SIGN_IDENTITY:--}
if [ "$SIGN_IDENTITY" = "-" ]; then
    codesign --force --sign - "$APP"
else
    # Notarization requires the hardened runtime; it in turn needs the Apple Events entitlement.
    codesign --force --sign "$SIGN_IDENTITY" --options runtime --timestamp \
        --entitlements EasyCleaner.entitlements "$APP"
fi
echo "Built $APP (v$VERSION, build $BUILD_NUMBER)"
