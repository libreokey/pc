#!/usr/bin/env bash
# Package exported Godot 4.4 macOS universal .app bundle into a /Applications .dmg installer.
#
# Usage:
#   packaging/macos/build_dmg.sh <version> <app_bundle_path> <output_dir>

set -euo pipefail

if [[ $# -lt 3 ]]; then
    echo "Usage: $0 <version> <app_bundle_path> <output_dir>" >&2
    exit 2
fi

VERSION="$1"
APP_BUNDLE="$2"
OUTPUT_DIR="$3"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

if [[ ! -d "$APP_BUNDLE" ]]; then
    echo "ERROR: macOS .app bundle not found at: ${APP_BUNDLE}" >&2
    exit 1
fi

if ! command -v hdiutil >/dev/null 2>&1; then
    echo "ERROR: hdiutil is required and only available on macOS" >&2
    exit 1
fi

mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR="$(cd "$OUTPUT_DIR" && pwd)"

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

DMG_STAGE="${WORK_DIR}/dmg_stage"
mkdir -p "$DMG_STAGE"

APP_NAME="$(basename "$APP_BUNDLE")"
cp -R "$APP_BUNDLE" "${DMG_STAGE}/${APP_NAME}"

# Ensure universal GDExtension dylib is embedded inside Contents/Frameworks if not already bundled
DYLIB_SRC="${REPO_ROOT}/rust/target/release/liblibreokey_gdext.dylib"
FRAMEWORKS_DIR="${DMG_STAGE}/${APP_NAME}/Contents/Frameworks"
if [[ -f "$DYLIB_SRC" && ! -f "${FRAMEWORKS_DIR}/liblibreokey_gdext.dylib" ]]; then
    mkdir -p "$FRAMEWORKS_DIR"
    cp "$DYLIB_SRC" "${FRAMEWORKS_DIR}/liblibreokey_gdext.dylib"
fi

# Include LICENSE and CREDITS alongside the app inside Resources
mkdir -p "${DMG_STAGE}/${APP_NAME}/Contents/Resources"
cp "${REPO_ROOT}/assets/CREDITS.md" "${DMG_STAGE}/${APP_NAME}/Contents/Resources/CREDITS.md"
cp "${REPO_ROOT}/LICENSE" "${DMG_STAGE}/${APP_NAME}/Contents/Resources/LICENSE"

# Create drag-and-drop /Applications symlink
ln -s /Applications "${DMG_STAGE}/Applications"

ARTIFACT="${OUTPUT_DIR}/LibreOkey-${VERSION}-universal.dmg"
rm -f "$ARTIFACT"

hdiutil create \
    -volname "LibreOkey ${VERSION}" \
    -srcfolder "$DMG_STAGE" \
    -ov \
    -format ULMO \
    "$ARTIFACT"

"${REPO_ROOT}/tools/check_bundle_size.sh" "$ARTIFACT"
echo "Built macOS DMG: ${ARTIFACT}"
