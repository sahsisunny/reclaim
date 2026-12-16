#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="${1:-${ROOT_DIR}/build/Reclaim.app}"
FINAL_DMG="${2:-${ROOT_DIR}/dist/Reclaim.dmg}"
SUBTITLE="${3:-If prompted on first open, allow in System Settings → Privacy & Security.}"
ICON_PATH="${ROOT_DIR}/Sources/ReclaimApp/Resources/AppIcon.icns"
BG_DIR="${ROOT_DIR}/dist/dmg-bg"
STAGING_DIR="${ROOT_DIR}/build/dmg-staging"
RW_DMG="${ROOT_DIR}/build/Reclaim-temp.dmg"
VOLUME_NAME="Reclaim"
VENV_DIR="${ROOT_DIR}/.build/dmg-venv"

if [[ ! -d "${APP_DIR}" ]]; then
    echo "Error: ${APP_DIR} not found. Run scripts/build-app.sh first." >&2
    exit 1
fi

if [[ -d "/Volumes/${VOLUME_NAME}" ]]; then
    hdiutil detach "/Volumes/${VOLUME_NAME}" -force >/dev/null 2>&1 || true
fi

mkdir -p "$(dirname "${FINAL_DMG}")" "${BG_DIR}"
rm -rf "${STAGING_DIR}" "${RW_DMG}" "${FINAL_DMG}"

echo "Rendering Retina DMG background..."
swift "${ROOT_DIR}/scripts/render_dmg_bg.swift" "${BG_DIR}/background.png" 1 "${SUBTITLE}"
swift "${ROOT_DIR}/scripts/render_dmg_bg.swift" "${BG_DIR}/background@2x.png" 2 "${SUBTITLE}"

resolve_dmgbuild() {
    if [[ -n "${DMGBUILD_BIN:-}" && -x "${DMGBUILD_BIN}" ]]; then
        echo "${DMGBUILD_BIN}"
        return 0
    fi
    if command -v dmgbuild >/dev/null 2>&1; then
        command -v dmgbuild
        return 0
    fi
    if [[ -x "${VENV_DIR}/bin/dmgbuild" ]]; then
        echo "${VENV_DIR}/bin/dmgbuild"
        return 0
    fi
    if command -v python3 >/dev/null 2>&1; then
        echo "Installing dmgbuild into ${VENV_DIR}..." >&2
        python3 -m venv "${VENV_DIR}"
        "${VENV_DIR}/bin/pip" install --quiet --upgrade pip dmgbuild
        if [[ -x "${VENV_DIR}/bin/dmgbuild" ]]; then
            echo "${VENV_DIR}/bin/dmgbuild"
            return 0
        fi
    fi
    return 1
}

if DMGBUILD="$(resolve_dmgbuild)"; then
    echo "Packaging styled DMG with dmgbuild..."
    "${DMGBUILD}" \
        -s "${ROOT_DIR}/scripts/dmg-settings.py" \
        -D "app_path=${APP_DIR}" \
        -D "background_path=${BG_DIR}/background.png" \
        -D "icon_path=${ICON_PATH}" \
        "${VOLUME_NAME}" \
        "${FINAL_DMG}"
else
    if [[ -n "${CI:-}" ]]; then
        echo "Error: dmgbuild is required in CI so Finder DMG styling is applied." >&2
        exit 1
    fi

    echo "dmgbuild unavailable; falling back to hdiutil + Finder AppleScript..."
    mkdir -p "${STAGING_DIR}/.background"
    cp -R "${APP_DIR}" "${STAGING_DIR}/Reclaim.app"
    ln -sfn /Applications "${STAGING_DIR}/Applications"
    if [[ -f "${ICON_PATH}" ]]; then
        cp "${ICON_PATH}" "${STAGING_DIR}/.VolumeIcon.icns"
    fi
    cp "${BG_DIR}/background@2x.png" "${STAGING_DIR}/.background/background.png"

    hdiutil create -volname "${VOLUME_NAME}" \
        -srcfolder "${STAGING_DIR}" \
        -ov -format UDRW \
        -fs HFS+ \
        "${RW_DMG}" >/dev/null

    MOUNT_OUT=$(hdiutil attach -readwrite -noverify -noautoopen "${RW_DMG}")
    MOUNT_POINT=$(echo "${MOUNT_OUT}" | grep -o '/Volumes/.*' | head -n 1 || true)

    if [[ -n "${MOUNT_POINT}" ]]; then
        SetFile -a C "${MOUNT_POINT}" 2>/dev/null || true

        osascript <<EOF
tell application "Finder"
    tell disk "${VOLUME_NAME}"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set pathbar visible of container window to false
        set sidebar width of container window to 0
        set bounds of container window to {240, 180, 900, 600}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 128
        set text size of viewOptions to 13
        set background picture of viewOptions to file ".background:background.png"
        set position of item "Reclaim.app" of container window to {185, 225}
        set position of item "Applications" of container window to {475, 225}
        close
        open
        update without registering applications
        delay 2
    end tell
end tell
EOF

        sync
        hdiutil detach "${MOUNT_POINT}" >/dev/null || hdiutil detach "${MOUNT_POINT}" -force >/dev/null
    fi

    hdiutil convert "${RW_DMG}" -format UDZO -imagekey zlib-level=9 -o "${FINAL_DMG}" >/dev/null
    rm -f "${RW_DMG}"
    rm -rf "${STAGING_DIR}"
fi

rm -rf "${BG_DIR}"
echo "Created ${FINAL_DMG}"
