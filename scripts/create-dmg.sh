#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${ROOT_DIR}"

"${SCRIPT_DIR}/build-app.sh"

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "${ROOT_DIR}/Resources/Info.plist")"
APP_DIR="${ROOT_DIR}/dist/PostureRadar.app"
DMG_NAME="PostureRadar-v${VERSION}-arm64.dmg"
DMG_PATH="${ROOT_DIR}/dist/${DMG_NAME}"
SHA_PATH="${DMG_PATH}.sha256"

STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "${STAGE_DIR}"' EXIT

cp -R "${APP_DIR}" "${STAGE_DIR}/PostureRadar.app"
ln -s /Applications "${STAGE_DIR}/Applications"

echo "==> Creating DMG: ${DMG_PATH}"
rm -f "${DMG_PATH}" "${SHA_PATH}"
hdiutil create \
    -volname "Posture Radar" \
    -srcfolder "${STAGE_DIR}" \
    -ov \
    -format UDZO \
    "${DMG_PATH}"

echo "==> Verifying DMG..."
hdiutil verify "${DMG_PATH}"

(cd "${ROOT_DIR}/dist" && shasum -a 256 "${DMG_NAME}" > "${DMG_NAME}.sha256")

echo ""
echo "DMG ready: ${DMG_PATH}"
echo "SHA-256:   ${SHA_PATH}"
cat "${SHA_PATH}"
