#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

CONFIG="release"
PACKAGE=0
TARGET=""
VERSION=""
SIGN_IDENTITY="${APPLE_CODESIGN_IDENTITY:--}"

for arg in "$@"; do
    case "$arg" in
        debug|release)
            CONFIG="$arg"
            ;;
        --package)
            PACKAGE=1
            ;;
        --target=*)
            TARGET="${arg#*=}"
            ;;
        --version=*)
            VERSION="${arg#*=}"
            ;;
        *)
            echo "Unknown argument: $arg" >&2
            echo "Usage: $0 [debug|release] [--package] [--target=macos15|macos26] [--version=X.Y.Z]" >&2
            exit 1
            ;;
    esac
done

if [ -z "$TARGET" ]; then
    HOST_MAJOR="$(sw_vers -productVersion 2>/dev/null | cut -d. -f1 || echo "15")"
    if [ "$HOST_MAJOR" -ge 26 ] 2>/dev/null; then
        TARGET="macos26"
    else
        TARGET="macos15"
    fi
fi

case "$TARGET" in
    macos15)
        MIN_OS="15.0"
        ARTIFACT_SUFFIX="macOS-15"
        DMG_SUBTITLE="macOS 15+ (Sequoia) • Offline Smart Review • Allow in Privacy & Security if prompted."
        ;;
    macos26)
        MIN_OS="26.0"
        ARTIFACT_SUFFIX="macOS-26"
        DMG_SUBTITLE="macOS 26+ (Apple Intelligence) • Allow in Privacy & Security if prompted."
        ;;
    *)
        echo "Unsupported --target value '$TARGET' (expected macos15 or macos26)" >&2
        exit 1
        ;;
esac

APP_DIR="$ROOT_DIR/build/Reclaim.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
HELPERS_DIR="$CONTENTS_DIR/Library/HelperTools"
DAEMONS_DIR="$CONTENTS_DIR/Library/LaunchDaemons"

echo "Building Reclaim, ReclaimHelper, and reclaim-bench ($CONFIG, target=$TARGET)..."
swift build -c "$CONFIG" --product Reclaim -Xswiftc -warnings-as-errors
swift build -c "$CONFIG" --product ReclaimHelper -Xswiftc -warnings-as-errors
if [ "$PACKAGE" -eq 1 ]; then
    swift build -c "$CONFIG" --product reclaim-bench -Xswiftc -warnings-as-errors
fi

BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

pkill -x Reclaim 2>/dev/null || true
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
/usr/libexec/PlistBuddy -c "Set :LSMinimumSystemVersion $MIN_OS" "$CONTENTS_DIR/Info.plist"

BUNDLE_VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$CONTENTS_DIR/Info.plist")"

if [ -d "$BIN_DIR/Reclaim_RulesEngine.bundle" ]; then
    cp -R "$BIN_DIR/Reclaim_RulesEngine.bundle" "$RESOURCES_DIR/"
fi
if [ -d "$BIN_DIR/Reclaim_ReclaimApp.bundle" ]; then
    cp -R "$BIN_DIR/Reclaim_ReclaimApp.bundle" "$RESOURCES_DIR/"
fi
if [ -f "$ROOT_DIR/Sources/ReclaimApp/Resources/AppIcon.icns" ]; then
    cp "$ROOT_DIR/Sources/ReclaimApp/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi

# Sign app bundle (uses APPLE_CODESIGN_IDENTITY if provided, otherwise ad-hoc '-' for local/CI builds)
if [ "$SIGN_IDENTITY" != "-" ]; then
    codesign --force --deep --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP_DIR"
else
    codesign --force --deep --sign - "$APP_DIR"
fi

echo "Built app bundle at: $APP_DIR (v$BUNDLE_VERSION, target=$TARGET, minOS=$MIN_OS)"

if [ "$PACKAGE" -eq 1 ]; then
    DIST_DIR="$ROOT_DIR/dist"
    mkdir -p "$DIST_DIR"

    ZIP_NAME="Reclaim-${ARTIFACT_SUFFIX}.zip"
    DMG_NAME="Reclaim-${ARTIFACT_SUFFIX}.dmg"
    CLI_ZIP_NAME="reclaim-bench-${ARTIFACT_SUFFIX}.zip"
    CHECKSUM_NAME="SHA256SUMS-${TARGET}.txt"

    rm -f "$DIST_DIR/$ZIP_NAME" "$DIST_DIR/$DMG_NAME" "$DIST_DIR/$CLI_ZIP_NAME" "$DIST_DIR/$CHECKSUM_NAME"

    echo "Creating $ZIP_NAME..."
    ditto -c -k --keepParent "$APP_DIR" "$DIST_DIR/$ZIP_NAME"

    echo "Creating $CLI_ZIP_NAME..."
    ditto -c -k "$BIN_DIR/reclaim-bench" "$DIST_DIR/$CLI_ZIP_NAME"

    echo "Creating styled $DMG_NAME..."
    "$ROOT_DIR/scripts/package-dmg.sh" "$APP_DIR" "$DIST_DIR/$DMG_NAME" "$DMG_SUBTITLE"

    (
        cd "$DIST_DIR"
        shasum -a 256 "$DMG_NAME" "$ZIP_NAME" "$CLI_ZIP_NAME" > "$CHECKSUM_NAME"
    )

    echo "Packaged release artifacts in: $DIST_DIR"
    ls -lh "$DIST_DIR"
fi
