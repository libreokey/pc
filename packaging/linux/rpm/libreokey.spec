%global debug_package %{nil}
%global _build_id_links none
# Do not strip the Godot binary (stripping destroys embedded .pck data).
%global __os_install_post %{nil}
%global _binary_payload w9.xzdio

Name:           libreokey
Version:        %{pkg_version}
Release:        1%{?dist}
Summary:        Modern open-source Turkish Okey (Classic & 101) desktop game
License:        MIT OR Apache-2.0
URL:            https://github.com/libreokey/pc
ExclusiveArch:  x86_64

AutoReqProv:    no
Requires:       glibc
Requires:       mesa-libGL
Requires:       libX11
Requires:       libXcursor
Requires:       libXext
Requires:       libXi
Requires:       libXinerama
Requires:       libXrandr
Requires:       alsa-lib

%description
LibreOkey is a modern, lightweight, open-source Turkish Okey desktop client
built with Godot 4.4 and the Rust libreokey/core rules engine. Supports
Classic Okey, 101 Okey (Unfolded and Folded), 4-player Solo and 2v2
Partnership, AI bots, interactive tutorials, and PIN-protected local
Hotseat pass-and-play.

%install
rm -rf %{buildroot}
install -dm755 %{buildroot}/opt/libreokey
install -m755 "%{stage_dir}/libreokey" %{buildroot}/opt/libreokey/libreokey
install -m755 "%{stage_dir}/liblibreokey_gdext.so" %{buildroot}/opt/libreokey/liblibreokey_gdext.so

for pck in "%{stage_dir}"/*.pck; do
    if [ -f "$pck" ]; then
        install -m644 "$pck" "%{buildroot}/opt/libreokey/$(basename "$pck")"
    fi
done

install -dm755 %{buildroot}%{_bindir}
cat > %{buildroot}%{_bindir}/libreokey <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
export LD_LIBRARY_PATH="/opt/libreokey:${LD_LIBRARY_PATH:-}"
exec /opt/libreokey/libreokey "$@"
EOF
chmod 0755 %{buildroot}%{_bindir}/libreokey

install -Dm644 "%{stage_dir}/libreokey.desktop" %{buildroot}%{_datadir}/applications/libreokey.desktop
install -Dm644 "%{stage_dir}/libreokey.svg" %{buildroot}%{_datadir}/icons/hicolor/scalable/apps/libreokey.svg
install -Dm644 "%{stage_dir}/io.libreokey.LibreOkey.metainfo.xml" %{buildroot}%{_datadir}/metainfo/io.libreokey.LibreOkey.metainfo.xml
install -Dm644 "%{stage_dir}/CREDITS.md" %{buildroot}%{_datadir}/doc/libreokey/CREDITS.md

%files
/opt/libreokey
%{_bindir}/libreokey
%{_datadir}/applications/libreokey.desktop
%{_datadir}/icons/hicolor/scalable/apps/libreokey.svg
%{_datadir}/metainfo/io.libreokey.LibreOkey.metainfo.xml
%{_datadir}/doc/libreokey/CREDITS.md

%changelog
* Sun Dec 06 2026 LibreOkey Contributors <dev@libreokey.io> - 0.1.0-1
- Initial Fedora/RPM desktop package for LibreOkey
