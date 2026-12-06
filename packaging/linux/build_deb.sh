#!/usr/bin/env bash
# Package exported Godot 4.4 Linux x86_64 build into a Debian/Ubuntu .deb package.
#
# Usage:
#   packaging/linux/build_deb.sh <version> <export_dir> <output_dir>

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

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

PKG_ROOT="${WORK_DIR}/libreokey_${VERSION}_amd64"
mkdir -p \
    "${PKG_ROOT}/DEBIAN" \
    "${PKG_ROOT}/opt/libreokey" \
    "${PKG_ROOT}/usr/bin" \
    "${PKG_ROOT}/usr/share/applications" \
    "${PKG_ROOT}/usr/share/icons/hicolor/scalable/apps" \
    "${PKG_ROOT}/usr/share/metainfo" \
    "${PKG_ROOT}/usr/share/doc/libreokey"

install -m 0755 "$BINARY" "${PKG_ROOT}/opt/libreokey/libreokey"
install -m 0755 "$GDEXT_LIB" "${PKG_ROOT}/opt/libreokey/liblibreokey_gdext.so"

for pck in "${EXPORT_DIR}"/*.pck; do
    if [[ -f "$pck" ]]; then
        install -m 0644 "$pck" "${PKG_ROOT}/opt/libreokey/$(basename "$pck")"
    fi
done

cat > "${PKG_ROOT}/usr/bin/libreokey" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
export LD_LIBRARY_PATH="/opt/libreokey:${LD_LIBRARY_PATH:-}"
exec /opt/libreokey/libreokey "$@"
EOF
chmod 0755 "${PKG_ROOT}/usr/bin/libreokey"

install -m 0644 "${SCRIPT_DIR}/libreokey.desktop" "${PKG_ROOT}/usr/share/applications/libreokey.desktop"
install -m 0644 "${REPO_ROOT}/assets/branding/libreokey.svg" "${PKG_ROOT}/usr/share/icons/hicolor/scalable/apps/libreokey.svg"
install -m 0644 "${SCRIPT_DIR}/io.libreokey.LibreOkey.metainfo.xml" \
    "${PKG_ROOT}/usr/share/metainfo/io.libreokey.LibreOkey.metainfo.xml"
install -m 0644 "${REPO_ROOT}/assets/CREDITS.md" "${PKG_ROOT}/usr/share/doc/libreokey/CREDITS.md"

INSTALLED_SIZE_KB="$(du -sk "${PKG_ROOT}/opt" "${PKG_ROOT}/usr" | awk '{s+=$1} END {print s}')"

cat > "${PKG_ROOT}/DEBIAN/control" <<EOF
Package: libreokey
Version: ${VERSION}
Section: games
Priority: optional
Architecture: amd64
Installed-Size: ${INSTALLED_SIZE_KB}
Depends: libc6, libgl1, libx11-6, libxcursor1, libxext6, libxi6, libxinerama1, libxrandr2, libasound2t64 | libasound2 | libpulse0
Maintainer: LibreOkey Contributors <dev@libreokey.io>
Homepage: https://github.com/libreokey/pc
Description: Open-source Turkish Okey (Classic & 101) desktop game
 LibreOkey is a modern, lightweight Turkish Okey desktop client built with
 Godot 4.4 and the Rust libreokey/core rules engine. Supports Classic Okey,
 101 Okey (Unfolded & Folded), 4-player Solo and 2v2 Partnership, AI bots,
 interactive tutorials, and PIN-protected local Hotseat pass-and-play.
EOF

ARTIFACT="${OUTPUT_DIR}/libreokey_${VERSION}_amd64.deb"
dpkg-deb --build --root-owner-group -Zxz -z9 "$PKG_ROOT" "$ARTIFACT"

"${REPO_ROOT}/tools/check_bundle_size.sh" "$ARTIFACT"
echo "Built Debian package: ${ARTIFACT}"
