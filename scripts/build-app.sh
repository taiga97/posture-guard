#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${ROOT_DIR}"

PLIST_PATH="${ROOT_DIR}/Resources/Info.plist"
ICON_PATH="${ROOT_DIR}/Resources/AppIcon.icns"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "${PLIST_PATH}")"

if [[ ! -f "${ICON_PATH}" ]]; then
    echo "Missing ${ICON_PATH}" >&2
    exit 1
fi

echo "==> Building Posture Radar (release)..."
swift build -c release

APP_DIR="${ROOT_DIR}/dist/PostureRadar.app"
CONTENTS_DIR="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

rm -rf "${APP_DIR}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

cp "${ROOT_DIR}/.build/release/PostureGuard" "${MACOS_DIR}/PostureGuard"
chmod +x "${MACOS_DIR}/PostureGuard"
cp "${PLIST_PATH}" "${CONTENTS_DIR}/Info.plist"
cp "${ICON_PATH}" "${RESOURCES_DIR}/AppIcon.icns"
cp -R "${ROOT_DIR}/Resources/ja.lproj" "${RESOURCES_DIR}/ja.lproj"
cp -R "${ROOT_DIR}/Resources/en.lproj" "${RESOURCES_DIR}/en.lproj"

SIGN_IDENTITY="${CODESIGN_IDENTITY:--}"
echo "==> Signing app bundle (${BUNDLE_ID}) with identity: ${SIGN_IDENTITY}"
codesign --force --deep --sign "${SIGN_IDENTITY}" --identifier "${BUNDLE_ID}" "${APP_DIR}"

echo "==> Verifying app bundle..."
plutil -lint "${CONTENTS_DIR}/Info.plist"
codesign --verify --deep --strict "${APP_DIR}"

echo ""
echo "Build complete: ${APP_DIR}"
echo "Launch with: open \"${APP_DIR}\""
