#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

CONFIG="release"
UNIVERSAL=0
PACKAGE=0
VERSION=""
SIGN_IDENTITY="${APPLE_CODESIGN_IDENTITY:--}"

for arg in "$@"; do
    case "$arg" in
        debug|release)
            CONFIG="$arg"
            ;;
        --universal)
            UNIVERSAL=1
            ;;
        --package)
            PACKAGE=1
            ;;
        --version=*)
            VERSION="${arg#*=}"
            ;;
        *)
            echo "Unknown argument: $arg" >&2
            echo "Usage: $0 [debug|release] [--universal] [--package] [--version=X.Y.Z]" >&2
            exit 1
            ;;
    esac
done

ARCH_FLAGS=()
if [ "$UNIVERSAL" -eq 1 ]; then
    ARCH_FLAGS=(--arch arm64 --arch x86_64)
fi

APP_DIR="$ROOT_DIR/build/Reclaim.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
HELPERS_DIR="$CONTENTS_DIR/Library/HelperTools"
DAEMONS_DIR="$CONTENTS_DIR/Library/LaunchDaemons"

echo "Building Reclaim, ReclaimHelper, and reclaim-bench ($CONFIG, universal=$UNIVERSAL)..."
swift build -c "$CONFIG" ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --product Reclaim -Xswiftc -warnings-as-errors
swift build -c "$CONFIG" ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --product ReclaimHelper -Xswiftc -warnings-as-errors
if [ "$PACKAGE" -eq 1 ]; then
    swift build -c "$CONFIG" ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --product reclaim-bench -Xswiftc -warnings-as-errors
fi

BIN_DIR="$(swift build -c "$CONFIG" ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR" "$HELPERS_DIR" "$DAEMONS_DIR"

cp "$BIN_DIR/Reclaim" "$MACOS_DIR/Reclaim"
cp "$BIN_DIR/ReclaimHelper" "$HELPERS_DIR/ReclaimHelper"
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
cp "$ROOT_DIR/Resources/com.sunnysahsi.reclaim.helper.plist" "$DAEMONS_DIR/com.sunnysahsi.reclaim.helper.plist"

if [ -n "$VERSION" ]; then
    CLEAN_VERSION="${VERSION#v}"
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $CLEAN_VERSION" "$CONTENTS_DIR/Info.plist"
fi

BUNDLE_VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$CONTENTS_DIR/Info.plist")"

if [ -d "$BIN_DIR/Reclaim_RulesEngine.bundle" ]; then
    cp -R "$BIN_DIR/Reclaim_RulesEngine.bundle" "$RESOURCES_DIR/"
fi
if [ -d "$BIN_DIR/Reclaim_SiftApp.bundle" ]; then
    cp -R "$BIN_DIR/Reclaim_SiftApp.bundle" "$RESOURCES_DIR/"
fi
if [ -f "$ROOT_DIR/Sources/SiftApp/Resources/AppIcon.icns" ]; then
    cp "$ROOT_DIR/Sources/SiftApp/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi

# Verify minimum macOS deployment target (15.0) and weak-linked FoundationModels (macOS 26+ AI)
LC_DUMP="$(otool -l "$MACOS_DIR/Reclaim")"
DYLIB_DUMP="$(otool -L -arch all "$MACOS_DIR/Reclaim")"
if ! printf '%s\n' "$LC_DUMP" | grep -q "minos 15.0"; then
    echo "ERROR: Expected minos 15.0 in Reclaim Mach-O header for macOS 15+ compatibility." >&2
    exit 1
fi
if printf '%s\n' "$DYLIB_DUMP" | grep "FoundationModels" | grep -qv "weak"; then
    echo "ERROR: FoundationModels must be weak-linked so macOS 15.x launches cleanly." >&2
    exit 1
fi
if [ "$UNIVERSAL" -eq 1 ]; then
    lipo -info "$MACOS_DIR/Reclaim"
fi

# Sign app bundle (uses APPLE_CODESIGN_IDENTITY if provided, otherwise ad-hoc '-' for local/CI builds)
if [ "$SIGN_IDENTITY" != "-" ]; then
    codesign --force --deep --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP_DIR"
else
    codesign --force --deep --sign - "$APP_DIR"
fi

echo "Built app bundle at: $APP_DIR (v$BUNDLE_VERSION)"

if [ "$PACKAGE" -eq 1 ]; then
    DIST_DIR="$ROOT_DIR/dist"
    DMG_STAGE="$ROOT_DIR/build/dmg-stage"
    rm -rf "$DIST_DIR" "$DMG_STAGE"
    mkdir -p "$DIST_DIR" "$DMG_STAGE"

    cp -R "$APP_DIR" "$DMG_STAGE/Reclaim.app"
    ln -s /Applications "$DMG_STAGE/Applications"

    ZIP_NAME="Reclaim-macOS-Universal.zip"
    DMG_NAME="Reclaim-macOS-Universal.dmg"
    CLI_ZIP_NAME="reclaim-bench-macOS-Universal.zip"
    if [ "$UNIVERSAL" -eq 0 ]; then
        HOST_ARCH="$(uname -m)"
        ZIP_NAME="Reclaim-macOS-${HOST_ARCH}.zip"
        DMG_NAME="Reclaim-macOS-${HOST_ARCH}.dmg"
        CLI_ZIP_NAME="reclaim-bench-macOS-${HOST_ARCH}.zip"
    fi

    echo "Creating $ZIP_NAME..."
    ditto -c -k --keepParent "$APP_DIR" "$DIST_DIR/$ZIP_NAME"

    echo "Creating $CLI_ZIP_NAME..."
    ditto -c -k "$BIN_DIR/reclaim-bench" "$DIST_DIR/$CLI_ZIP_NAME"

    echo "Creating $DMG_NAME..."
    hdiutil create -volname "Reclaim" -srcfolder "$DMG_STAGE" -ov -format UDZO "$DIST_DIR/$DMG_NAME" >/dev/null
    rm -rf "$DMG_STAGE"

    (
        cd "$DIST_DIR"
        shasum -a 256 "$DMG_NAME" "$ZIP_NAME" "$CLI_ZIP_NAME" > SHA256SUMS.txt
    )

    echo "Packaged release artifacts in: $DIST_DIR"
    ls -lh "$DIST_DIR"
fi
