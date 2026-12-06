#!/usr/bin/env bash
# Package exported Godot 4.4 Linux x86_64 build into a Fedora/RHEL .rpm package.
#
# Usage:
#   packaging/linux/build_rpm.sh <version> <export_dir> <output_dir>

set -euo pipefail

if [[ $# -lt 3 ]]; then
    echo "Usage: $0 <version> <export_dir> <output_dir>" >&2
    exit 2
fi

VERSION="$1"
RPM_VERSION="${VERSION//-/.}"
EXPORT_DIR="$(cd "$2" && pwd)"
OUTPUT_DIR="$3"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR="$(cd "$OUTPUT_DIR" && pwd)"

if ! command -v rpmbuild >/dev/null 2>&1; then
    echo "ERROR: rpmbuild not found in PATH (install the 'rpm' / 'rpm-build' package)" >&2
    exit 1
fi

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

STAGE_DIR="${WORK_DIR}/stage"
RPM_TOPDIR="${WORK_DIR}/rpmbuild"
mkdir -p "$STAGE_DIR" \
    "${RPM_TOPDIR}/BUILD" \
    "${RPM_TOPDIR}/RPMS" \
    "${RPM_TOPDIR}/SOURCES" \
    "${RPM_TOPDIR}/SPECS" \
    "${RPM_TOPDIR}/SRPMS"

install -m 0755 "$BINARY" "${STAGE_DIR}/libreokey"
install -m 0755 "$GDEXT_LIB" "${STAGE_DIR}/liblibreokey_gdext.so"
for pck in "${EXPORT_DIR}"/*.pck; do
    if [[ -f "$pck" ]]; then
        install -m 0644 "$pck" "${STAGE_DIR}/$(basename "$pck")"
    fi
done
install -m 0644 "${SCRIPT_DIR}/libreokey.desktop" "${STAGE_DIR}/libreokey.desktop"
install -m 0644 "${REPO_ROOT}/assets/branding/libreokey.svg" "${STAGE_DIR}/libreokey.svg"
install -m 0644 "${SCRIPT_DIR}/io.libreokey.LibreOkey.metainfo.xml" \
    "${STAGE_DIR}/io.libreokey.LibreOkey.metainfo.xml"
install -m 0644 "${REPO_ROOT}/assets/CREDITS.md" "${STAGE_DIR}/CREDITS.md"

cp "${SCRIPT_DIR}/rpm/libreokey.spec" "${RPM_TOPDIR}/SPECS/libreokey.spec"

rpmbuild -bb \
    --target x86_64 \
    --define "_topdir ${RPM_TOPDIR}" \
    --define "pkg_version ${RPM_VERSION}" \
    --define "stage_dir ${STAGE_DIR}" \
    --define "dist %{nil}" \
    "${RPM_TOPDIR}/SPECS/libreokey.spec"

BUILT_RPM="$(find "${RPM_TOPDIR}/RPMS" -name '*.rpm' -type f | head -n 1)"
if [[ -z "$BUILT_RPM" || ! -f "$BUILT_RPM" ]]; then
    echo "ERROR: rpmbuild did not produce an .rpm file" >&2
    exit 1
fi

ARTIFACT="${OUTPUT_DIR}/libreokey-${RPM_VERSION}-1.x86_64.rpm"
cp "$BUILT_RPM" "$ARTIFACT"

"${REPO_ROOT}/tools/check_bundle_size.sh" "$ARTIFACT"
echo "Built RPM package: ${ARTIFACT}"
