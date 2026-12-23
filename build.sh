#!/bin/bash
#
# Builds Plotter with swiftc only (no Xcode project), for the iOS Simulator or for a real iPhone
# or iPad:
#
#   ./build.sh            build/Plotter.app       for the Simulator
#   ./build.sh --iphone   build/Plotter-1.0.ipa   for an iPhone or iPad
#
# The app is put together the same way for both:
#
#   Plotter.app/
#   ├── Info.plist
#   ├── Plotter              (executable, arm64)
#   ├── Assets.car           (app icon, compiled by actool)
#   └── _CodeSignature/      (ad-hoc signature)
#
# The .ipa is a zip with the app in a folder Payload. An iPhone only starts apps that are signed
# through an Apple Account, and that is up to whoever installs it: the tool they use (AltStore,
# Sideloadly) replaces the ad-hoc signature with theirs. See README, "On your own iPhone".
#
# Requirements: macOS 26 and Xcode 26, or later (for the iOS SDK, which the command line tools
# alone do not include).
#
# Usage: ./build.sh [--test] [--iphone]
#   --test     first compiles and runs the math-engine tests (Tests/main.swift) on the Mac
#   --iphone   builds for a real iPhone or iPad instead of the Simulator
#
# Every run starts by emptying build/. Set STRICT=1 to treat compiler warnings as errors. Set
# ARCH=x86_64 to build for the Simulator of an Intel Mac.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
PLIST="$ROOT/Resources/Info.plist"
APP_NAME="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$PLIST")"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST")"
MIN_IOS="$(/usr/libexec/PlistBuddy -c 'Print :MinimumOSVersion' "$PLIST")"
BUILD="$ROOT/build"

RUN_TESTS=0
IPHONE=0
for arg in "$@"; do
    case "$arg" in
        --test) RUN_TESTS=1 ;;
        --iphone) IPHONE=1 ;;
        *) echo "Unknown option: $arg" >&2; exit 2 ;;
    esac
done

if [[ "$IPHONE" == "1" ]]; then
    PLATFORM=iphoneos
    SUPPORTED_PLATFORM=iPhoneOS
    TARGET="arm64-apple-ios$MIN_IOS"
    APP="$BUILD/Payload/$APP_NAME.app"
else
    PLATFORM=iphonesimulator
    SUPPORTED_PLATFORM=iPhoneSimulator
    TARGET="${ARCH:-arm64}-apple-ios$MIN_IOS-simulator"
    APP="$BUILD/$APP_NAME.app"
fi
SDK="$(xcrun --sdk "$PLATFORM" --show-sdk-path)"

FLAGS=(-swift-version 6 -O)
if [[ "${STRICT:-0}" == "1" ]]; then
    FLAGS+=(-warnings-as-errors)
fi

rm -rf "$BUILD"
mkdir -p "$APP" "$BUILD/obj" "$BUILD/Assets.xcassets/AppIcon.appiconset"

if [[ "$RUN_TESTS" == "1" ]]; then
    # The math engine uses only Foundation, so its tests run on the Mac itself.
    echo "==> Testing the math engine"
    xcrun --sdk macosx swiftc "${FLAGS[@]}" \
        -sdk "$(xcrun --sdk macosx --show-sdk-path)" \
        -target "$(uname -m)-apple-macos26.0" \
        "$ROOT"/Sources/Math/*.swift "$ROOT"/Tests/main.swift \
        -o "$BUILD/obj/MathTests"
    "$BUILD/obj/MathTests"
fi

echo "==> Compiling $APP_NAME for $TARGET"
xcrun --sdk "$PLATFORM" swiftc "${FLAGS[@]}" -sdk "$SDK" -parse-as-library \
    -target "$TARGET" \
    "$ROOT"/Sources/Math/*.swift "$ROOT"/Sources/App/*.swift \
    -o "$APP/$APP_NAME"

echo "==> Compiling the app icon"
cp "$ROOT/Icon/AppIcon.png" "$BUILD/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
cat > "$BUILD/Assets.xcassets/Contents.json" <<'JSON'
{ "info": { "author": "xcode", "version": 1 } }
JSON
cat > "$BUILD/Assets.xcassets/AppIcon.appiconset/Contents.json" <<'JSON'
{
  "images": [ { "filename": "AppIcon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024" } ],
  "info": { "author": "xcode", "version": 1 }
}
JSON
xcrun actool "$BUILD/Assets.xcassets" \
    --compile "$APP" \
    --platform "$PLATFORM" \
    --minimum-deployment-target "$MIN_IOS" \
    --target-device iphone --target-device ipad \
    --app-icon AppIcon \
    --output-partial-info-plist "$BUILD/icon-info.plist" > "$BUILD/actool.log" 2>&1 \
    || { cat "$BUILD/actool.log"; exit 1; }

echo "==> Assembling $APP"
cp "$PLIST" "$APP/Info.plist"
/usr/libexec/PlistBuddy -c "Merge $BUILD/icon-info.plist" "$APP/Info.plist"
/usr/libexec/PlistBuddy -c 'Add :CFBundleSupportedPlatforms array' \
    -c "Add :CFBundleSupportedPlatforms:0 string $SUPPORTED_PLATFORM" "$APP/Info.plist"
plutil -lint "$APP/Info.plist" > /dev/null

echo "==> Signing (ad-hoc)"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"

if [[ "$IPHONE" == "1" ]]; then
    IPA="$BUILD/$APP_NAME-$VERSION.ipa"
    echo "==> Packing $IPA"
    (cd "$BUILD" && zip -q -r -X "$IPA" Payload)
    echo "==> Done: $IPA"
else
    echo "==> Done: $APP"
fi
