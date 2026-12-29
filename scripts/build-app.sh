#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${ROOT_DIR}"

echo "==> Building PostureGuard (release)..."
swift build -c release

APP_DIR="${ROOT_DIR}/dist/PostureGuard.app"
CONTENTS_DIR="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

rm -rf "${APP_DIR}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

cp "${ROOT_DIR}/.build/release/PostureGuard" "${MACOS_DIR}/PostureGuard"
chmod +x "${MACOS_DIR}/PostureGuard"
cp "${ROOT_DIR}/Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"

SIGN_IDENTITY="${CODESIGN_IDENTITY:--}"
echo "==> Signing app bundle with identity: ${SIGN_IDENTITY}"
codesign --force --deep --sign "${SIGN_IDENTITY}" --identifier com.local.posture-guard "${APP_DIR}"

echo "==> Verifying app bundle..."
plutil -lint "${CONTENTS_DIR}/Info.plist"
codesign --verify --deep --strict "${APP_DIR}"

echo ""
echo "Build complete: ${APP_DIR}"
echo "Launch with: open \"${APP_DIR}\""
