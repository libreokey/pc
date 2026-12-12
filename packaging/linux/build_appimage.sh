#!/usr/bin/env bash
# Package exported Godot 4.4 Linux x86_64 build into a self-contained AppImage.
#
# Usage:
#   packaging/linux/build_appimage.sh <version> <export_dir> <output_dir>
#
# Expects <export_dir> to contain libreokey.x86_64 (or libreokey) and liblibreokey_gdext.so.
# Uses $APPIMAGETOOL if set, otherwise looks up appimagetool in PATH.

set -euo pipefail

if [[ $# -lt 3 ]]; then
    echo "Usage: $0 <version> <export_dir> <output_dir>" >&2
    exit 2
fi

VERSION="$1"
EXPORT_DIR="$(cd "$2" && pwd)"
OUTPUT_DIR="$3"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR="$(cd "$OUTPUT_DIR" && pwd)"

BINARY=""
if [[ -f "${EXPORT_DIR}/libreokey.x86_64" ]]; then
    BINARY="${EXPORT_DIR}/libreokey.x86_64"
elif [[ -f "${EXPORT_DIR}/libreokey" ]]; then
    BINARY="${EXPORT_DIR}/libreokey"
else
    echo "ERROR: could not find libreokey.x86_64 or libreokey in ${EXPORT_DIR}" >&2
    exit 1
fi

GDEXT_LIB="${EXPORT_DIR}/liblibreokey_gdext.so"
if [[ ! -f "$GDEXT_LIB" ]]; then
    GDEXT_LIB="${REPO_ROOT}/rust/target/release/liblibreokey_gdext.so"
fi
if [[ ! -f "$GDEXT_LIB" ]]; then
    echo "ERROR: liblibreokey_gdext.so not found in ${EXPORT_DIR} or rust/target/release/" >&2
    exit 1
fi

APPIMAGETOOL="${APPIMAGETOOL:-$(command -v appimagetool || command -v appimagetool-x86_64.AppImage || true)}"
if [[ -z "$APPIMAGETOOL" ]]; then
    echo "ERROR: appimagetool not found in PATH (or set APPIMAGETOOL env var)" >&2
    exit 1
fi

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

APPDIR="${WORK_DIR}/LibreOkey.AppDir"
mkdir -p \
    "${APPDIR}/usr/bin" \
    "${APPDIR}/usr/share/applications" \
    "${APPDIR}/usr/share/icons/hicolor/scalable/apps" \
    "${APPDIR}/usr/share/metainfo" \
    "${APPDIR}/usr/share/doc/libreokey"

install -m 0755 "$BINARY" "${APPDIR}/usr/bin/libreokey"
install -m 0755 "$GDEXT_LIB" "${APPDIR}/usr/bin/liblibreokey_gdext.so"

# Copy external .pck if not embedded
for pck in "${EXPORT_DIR}"/*.pck; do
    if [[ -f "$pck" ]]; then
        install -m 0644 "$pck" "${APPDIR}/usr/bin/$(basename "$pck")"
    fi
done

install -m 0644 "${SCRIPT_DIR}/libreokey.desktop" "${APPDIR}/usr/share/applications/libreokey.desktop"
install -m 0644 "${SCRIPT_DIR}/libreokey.desktop" "${APPDIR}/libreokey.desktop"

install -m 0644 "${REPO_ROOT}/assets/branding/libreokey.svg" "${APPDIR}/usr/share/icons/hicolor/scalable/apps/libreokey.svg"
install -m 0644 "${REPO_ROOT}/assets/branding/libreokey.svg" "${APPDIR}/libreokey.svg"
ln -sf "libreokey.svg" "${APPDIR}/.DirIcon"

install -m 0644 "${SCRIPT_DIR}/io.libreokey.LibreOkey.metainfo.xml" \
    "${APPDIR}/usr/share/metainfo/io.libreokey.LibreOkey.metainfo.xml"
install -m 0644 "${REPO_ROOT}/assets/CREDITS.md" "${APPDIR}/usr/share/doc/libreokey/CREDITS.md"
install -m 0644 "${REPO_ROOT}/LICENSE" "${APPDIR}/usr/share/doc/libreokey/LICENSE"

cat > "${APPDIR}/AppRun" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export LD_LIBRARY_PATH="${HERE}/usr/bin:${LD_LIBRARY_PATH:-}"
exec "${HERE}/usr/bin/libreokey" "$@"
EOF
chmod 0755 "${APPDIR}/AppRun"

ARTIFACT="${OUTPUT_DIR}/LibreOkey-${VERSION}-x86_64.AppImage"
ARCH=x86_64 APPIMAGE_EXTRACT_AND_RUN=1 "$APPIMAGETOOL" --no-appstream "$APPDIR" "$ARTIFACT"
chmod 0755 "$ARTIFACT"

"${REPO_ROOT}/tools/check_bundle_size.sh" "$ARTIFACT"
echo "Built AppImage: ${ARTIFACT}"
