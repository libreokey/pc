#!/usr/bin/env python3
"""Static and structural verifier for the libreokey/pc Godot 4.4 + Rust GDExtension project.

Checks:
  1. Portrait SVGs (8 files, valid XML, < 3 KB each) and branding SVG.
  2. Audio OGG/Vorbis SFX (8 files, OggS + vorbis headers, matching AudioManager.SFX_PATHS).
  3. assets/CREDITS.md coverage for all portraits and SFX files.
  4. assets/i18n/translations.csv structure, uniqueness, non-empty TR/EN values,
     and full coverage for every tr()/TranslationServer.translate() key used in GDScript.
  5. Every res:// path referenced in project.godot, scenes/*.tscn, and scripts/*.gd exists.
  6. .tscn structural integrity (load_steps, ExtResource/SubResource IDs, %UniqueNode bindings).
  7. Rust #[func] exports vs GDScript bridge.call(...) invocations.
  8. Asset size budget and (when built) stripped native GDExtension size budget.
  9. Packaging XML metadata validity (AppStream metainfo) when present.
"""

from __future__ import annotations

import csv
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

REQUIRED_PORTRAITS = [f"portrait_{i:02d}.svg" for i in range(1, 9)]
PORTRAIT_MAX_BYTES = 3072  # Strictly < 3 KB per portrait SVG

REQUIRED_SFX = [
    "tile_select.ogg",
    "tile_draw.ogg",
    "tile_discard.ogg",
    "tile_sort.ogg",
    "meld_open.ogg",
    "guard_warn.ogg",
    "indicator_declare.ogg",
    "round_win.ogg",
]

ASSETS_MAX_BYTES = 1024 * 1024  # 1 MiB ceiling for all static assets combined
NATIVE_LIB_MAX_BYTES = 15 * 1024 * 1024  # 15 MiB ceiling for stripped GDExtension library
BUNDLE_MAX_BYTES = 50 * 1024 * 1024  # 50 MiB total release bundle ceiling


def strip_gdscript_strings_and_comments(source: str) -> str:
    """Remove string literals and # comments so %UniqueNode scanning ignores format specifiers."""
    out: list[str] = []
    i = 0
    n = len(source)
    while i < n:
        ch = source[i]
        if ch == "#":
            while i < n and source[i] != "\n":
                i += 1
            continue
        if ch in ('"', "'"):
            quote = ch
            i += 1
            while i < n:
                if source[i] == "\\" and i + 1 < n:
                    i += 2
                    continue
                if source[i] == quote:
                    i += 1
                    break
                i += 1
            out.append(" ")
            continue
        out.append(ch)
        i += 1
    return "".join(out)


class Verifier:
    def __init__(self) -> None:
        self.errors: list[str] = []
        self.warnings: list[str] = []
        self.checks_passed: list[str] = []

    def fail(self, msg: str) -> None:
        self.errors.append(msg)

    def warn(self, msg: str) -> None:
        self.warnings.append(msg)

    def ok(self, msg: str) -> None:
        self.checks_passed.append(msg)

    def check_svgs(self) -> None:
        portraits_dir = ROOT / "assets" / "portraits"
        branding_svg = ROOT / "assets" / "branding" / "libreokey.svg"

        if not branding_svg.is_file():
            self.fail(f"Missing branding SVG: {branding_svg.relative_to(ROOT)}")
        else:
            self._validate_svg(branding_svg)

        for name in REQUIRED_PORTRAITS:
            path = portraits_dir / name
            if not path.is_file():
                self.fail(f"Missing portrait SVG: {path.relative_to(ROOT)}")
                continue
            size = path.stat().st_size
            if size == 0 or size >= PORTRAIT_MAX_BYTES:
                self.fail(
                    f"Portrait SVG {name} size {size} bytes violates 0 < size < {PORTRAIT_MAX_BYTES}"
                )
            self._validate_svg(path)

        # Validate PortraitCatalog references all 8 portraits
        catalog_path = ROOT / "scripts" / "portrait_catalog.gd"
        if catalog_path.is_file():
            catalog_text = catalog_path.read_text(encoding="utf-8")
            for name in REQUIRED_PORTRAITS:
                if name not in catalog_text:
                    self.fail(f"scripts/portrait_catalog.gd does not reference {name}")
        else:
            self.fail("Missing scripts/portrait_catalog.gd")

        self.ok(f"SVGs validated ({len(REQUIRED_PORTRAITS)} portraits < 3 KB each + branding)")

    def _validate_svg(self, path: Path) -> None:
        try:
            tree = ET.parse(path)
            root = tree.getroot()
            tag = root.tag.split("}")[-1]
            if tag != "svg":
                self.fail(f"{path.relative_to(ROOT)} root tag is <{tag}>, expected <svg>")
        except ET.ParseError as exc:
            self.fail(f"Invalid SVG XML in {path.relative_to(ROOT)}: {exc}")

    def check_audio(self) -> None:
        audio_dir = ROOT / "assets" / "audio"
        audio_mgr_path = ROOT / "scripts" / "audio_manager.gd"
        if not audio_mgr_path.is_file():
            self.fail("Missing scripts/audio_manager.gd")
            return
        audio_mgr_text = audio_mgr_path.read_text(encoding="utf-8")

        total_bytes = 0
        for name in REQUIRED_SFX:
            path = audio_dir / name
            if not path.is_file():
                self.fail(f"Missing audio file: {path.relative_to(ROOT)}")
                continue
            data = path.read_bytes()
            total_bytes += len(data)
            if len(data) < 64:
                self.fail(f"Audio file too small ({len(data)} bytes): {name}")
            if not data.startswith(b"OggS"):
                self.fail(f"Audio file {name} does not start with OggS container magic")
            if b"\x01vorbis" not in data[:128]:
                self.fail(f"Audio file {name} does not contain Vorbis identification header")
            if f"res://assets/audio/{name}" not in audio_mgr_text:
                self.fail(f"scripts/audio_manager.gd does not reference res://assets/audio/{name}")

        self.ok(f"Audio OGG/Vorbis validated ({len(REQUIRED_SFX)} files, {total_bytes / 1024:.1f} KiB total)")

    def check_credits(self) -> None:
        credits_path = ROOT / "assets" / "CREDITS.md"
        if not credits_path.is_file():
            self.fail("Missing assets/CREDITS.md")
            return
        text = credits_path.read_text(encoding="utf-8")
        for name in REQUIRED_PORTRAITS:
            if name not in text:
                self.fail(f"assets/CREDITS.md missing attribution entry for {name}")
        for name in REQUIRED_SFX:
            if name not in text:
                self.fail(f"assets/CREDITS.md missing attribution entry for {name}")
        if "CC0" not in text:
            self.fail("assets/CREDITS.md does not document CC0 license")
        self.ok("assets/CREDITS.md covers all portraits and SFX with CC0 licensing")

    def check_translations(self) -> None:
        csv_path = ROOT / "assets" / "i18n" / "translations.csv"
        if not csv_path.is_file():
            self.fail("Missing assets/i18n/translations.csv")
            return

        keys: set[str] = set()
        with csv_path.open("r", encoding="utf-8", newline="") as handle:
            reader = csv.reader(handle)
            try:
                header = next(reader)
            except StopIteration:
                self.fail("assets/i18n/translations.csv is empty")
                return

            if header != ["keys", "tr", "en"]:
                self.fail(f"translations.csv header is {header}, expected ['keys', 'tr', 'en']")

            for line_no, row in enumerate(reader, start=2):
                if not row or all(cell.strip() == "" for cell in row):
                    continue
                if len(row) != 3:
                    self.fail(f"translations.csv line {line_no} has {len(row)} columns, expected 3: {row}")
                    continue
                key, tr_val, en_val = row[0].strip(), row[1].strip(), row[2].strip()
                if not key:
                    self.fail(f"translations.csv line {line_no} has empty key")
                    continue
                if key in keys:
                    self.fail(f"translations.csv duplicate key '{key}' at line {line_no}")
                keys.add(key)
                if not tr_val:
                    self.fail(f"translations.csv key '{key}' has empty 'tr' translation")
                if not en_val:
                    self.fail(f"translations.csv key '{key}' has empty 'en' translation")

        # Scan all scripts for tr("KEY") / TranslationServer.translate("KEY") / name_key constants
        key_patterns = [
            re.compile(r'\btr\(\s*"([A-Z][A-Z0-9_]+)"'),
            re.compile(r'\bTranslationServer\.translate\(\s*"([A-Z][A-Z0-9_]+)"'),
            re.compile(r'"name_key"\s*:\s*"([A-Z][A-Z0-9_]+)"'),
            re.compile(r'key:\s*"([A-Z][A-Z0-9_]+)"'),
        ]
        referenced_keys: dict[str, set[str]] = {}
        for gd_file in sorted((ROOT / "scripts").glob("*.gd")):
            text = gd_file.read_text(encoding="utf-8")
            for pattern in key_patterns:
                for match in pattern.finditer(text):
                    k = match.group(1)
                    referenced_keys.setdefault(k, set()).add(gd_file.name)

        missing_keys = sorted(k for k in referenced_keys if k not in keys)
        for key in missing_keys:
            files = ", ".join(sorted(referenced_keys[key]))
            self.fail(f"Missing i18n key '{key}' in translations.csv (used in {files})")

        self.ok(
            f"i18n CSV validated ({len(keys)} keys, {len(referenced_keys)} GDScript keys matched, TR+EN complete)"
        )

    def check_res_paths(self) -> None:
        res_re = re.compile(r'res://([A-Za-z0-9_./-]+)')
        files_to_scan: list[Path] = [ROOT / "project.godot"]
        files_to_scan.extend(sorted((ROOT / "scenes").glob("*.tscn")))
        files_to_scan.extend(sorted((ROOT / "scripts").glob("*.gd")))

        checked = 0
        for file_path in files_to_scan:
            text = file_path.read_text(encoding="utf-8")
            for match in res_re.finditer(text):
                rel = match.group(1)
                if rel.endswith("/"):
                    continue
                target = ROOT / rel
                checked += 1
                if not target.exists():
                    self.fail(
                        f"Broken res:// reference 'res://{rel}' in {file_path.relative_to(ROOT)}"
                    )

        self.ok(f"All {checked} res:// path references resolve on disk")

    def check_scenes(self) -> None:
        ext_res_re = re.compile(r'^\[ext_resource\b[^\]]*\bid="([^"]+)"', re.MULTILINE)
        sub_res_re = re.compile(r'^\[sub_resource\b[^\]]*\bid="([^"]+)"', re.MULTILINE)
        ext_use_re = re.compile(r'ExtResource\(\s*"([^"]+)"\s*\)')
        sub_use_re = re.compile(r'SubResource\(\s*"([^"]+)"\s*\)')
        header_re = re.compile(r'^\[gd_scene\b([^\]]*)\]', re.MULTILINE)
        load_steps_re = re.compile(r'\bload_steps=(\d+)')
        node_header_re = re.compile(r'^\[node\s+name="([^"]+)"[^\]]*\]', re.MULTILINE)
        script_ext_re = re.compile(
            r'^\[ext_resource\s+type="Script"\s+path="res://([^"]+)"[^\]]*\bid="([^"]+)"',
            re.MULTILINE,
        )

        scenes = sorted((ROOT / "scenes").glob("*.tscn"))
        for scene_path in scenes:
            text = scene_path.read_text(encoding="utf-8")
            rel_scene = scene_path.relative_to(ROOT)

            ext_ids = ext_res_re.findall(text)
            sub_ids = sub_res_re.findall(text)

            header_match = header_re.search(text)
            if not header_match:
                self.fail(f"{rel_scene}: missing [gd_scene ...] header")
            else:
                expected_steps = 1 + len(ext_ids) + len(sub_ids)
                ls_match = load_steps_re.search(header_match.group(1))
                if ls_match:
                    actual_steps = int(ls_match.group(1))
                    if actual_steps != expected_steps:
                        self.fail(
                            f"{rel_scene}: load_steps={actual_steps}, expected {expected_steps} "
                            f"(1 + {len(ext_ids)} ext + {len(sub_ids)} sub)"
                        )

            ext_set = set(ext_ids)
            sub_set = set(sub_ids)
            for used in ext_use_re.findall(text):
                if used not in ext_set:
                    self.fail(f"{rel_scene}: undefined ExtResource(\"{used}\")")
            for used in sub_use_re.findall(text):
                if used not in sub_set:
                    self.fail(f"{rel_scene}: undefined SubResource(\"{used}\")")

            # Collect unique_name_in_owner nodes
            unique_nodes: set[str] = set()
            node_matches = list(node_header_re.finditer(text))
            for idx, m in enumerate(node_matches):
                start = m.end()
                end = node_matches[idx + 1].start() if idx + 1 < len(node_matches) else len(text)
                block = text[start:end]
                if "unique_name_in_owner = true" in block:
                    unique_nodes.add(m.group(1))

            # Find root script attached to first [node ...]
            script_map = {ext_id: path for path, ext_id in script_ext_re.findall(text)}
            if node_matches:
                first_start = node_matches[0].end()
                first_end = node_matches[1].start() if len(node_matches) > 1 else len(text)
                root_block = text[first_start:first_end]
                root_script_match = re.search(r'script\s*=\s*ExtResource\(\s*"([^"]+)"\s*\)', root_block)
                if root_script_match and root_script_match.group(1) in script_map:
                    script_rel = script_map[root_script_match.group(1)]
                    script_path = ROOT / script_rel
                    if script_path.is_file():
                        stripped = strip_gdscript_strings_and_comments(
                            script_path.read_text(encoding="utf-8")
                        )
                        for u_match in re.finditer(
                            r'(?<![A-Za-z0-9_])%([A-Z][A-Za-z0-9_]*)', stripped
                        ):
                            node_name = u_match.group(1)
                            if node_name not in unique_nodes:
                                self.fail(
                                    f"{script_rel} references %{node_name}, which is not a "
                                    f"unique_name_in_owner node in {rel_scene}"
                                )

        self.ok(f"All {len(scenes)} .tscn scenes validated (load_steps, resources, %UniqueNode bindings)")

    def check_rust_gdscript_bridge(self) -> None:
        rust_src = ROOT / "rust" / "src"
        if not rust_src.is_dir():
            self.fail("Missing rust/src directory")
            return

        # Extract #[func] pub fn <name> from rust/src/*.rs
        func_re = re.compile(r'#\[func\]\s*(?:#\[[^\]]*\]\s*)*(?:pub\s+)?fn\s+([a-zA-Z0-9_]+)\s*\(')
        exported_funcs: set[str] = set()
        for rs_file in sorted(rust_src.rglob("*.rs")):
            text = rs_file.read_text(encoding="utf-8")
            exported_funcs.update(func_re.findall(text))

        if not exported_funcs:
            self.fail("No #[func] exports found in rust/src/*.rs")
            return

        call_re = re.compile(r'\b_?bridge\.call\(\s*"([a-zA-Z0-9_]+)"')
        called_funcs: dict[str, set[str]] = {}
        for gd_file in sorted((ROOT / "scripts").glob("*.gd")):
            text = gd_file.read_text(encoding="utf-8")
            for m in call_re.finditer(text):
                fn_name = m.group(1)
                called_funcs.setdefault(fn_name, set()).add(gd_file.name)

        missing = sorted(fn for fn in called_funcs if fn not in exported_funcs)
        for fn in missing:
            files = ", ".join(sorted(called_funcs[fn]))
            self.fail(f"GDScript calls bridge.{fn}() in {files}, but no Rust #[func] fn {fn} exists")

        self.ok(
            f"Rust GDExtension bridge verified ({len(called_funcs)} called methods matched against "
            f"{len(exported_funcs)} #[func] exports)"
        )

    def check_size_budgets(self) -> None:
        assets_dir = ROOT / "assets"
        assets_bytes = sum(p.stat().st_size for p in assets_dir.rglob("*") if p.is_file())
        if assets_bytes >= ASSETS_MAX_BYTES:
            self.fail(
                f"Total assets/ size {assets_bytes} bytes exceeds {ASSETS_MAX_BYTES} bytes budget"
            )

        native_candidates = [
            ROOT / "rust" / "target" / "release" / "liblibreokey_gdext.so",
            ROOT / "rust" / "target" / "release" / "libreokey_gdext.dll",
            ROOT / "rust" / "target" / "release" / "liblibreokey_gdext.dylib",
        ]
        found_native = [p for p in native_candidates if p.is_file()]
        if found_native:
            for lib in found_native:
                lib_bytes = lib.stat().st_size
                if lib_bytes >= NATIVE_LIB_MAX_BYTES:
                    self.fail(
                        f"Native library {lib.name} size {lib_bytes / (1024 * 1024):.2f} MiB "
                        f"exceeds {NATIVE_LIB_MAX_BYTES / (1024 * 1024):.1f} MiB ceiling"
                    )
                combined = assets_bytes + lib_bytes
                if combined >= BUNDLE_MAX_BYTES:
                    self.fail(
                        f"Assets + {lib.name} ({combined} bytes) already exceeds 50 MiB bundle budget"
                    )
                self.ok(
                    f"Size budget OK: assets={assets_bytes / 1024:.1f} KiB, "
                    f"{lib.name}={lib_bytes / (1024 * 1024):.2f} MiB "
                    f"(well below 50 MiB total bundle budget)"
                )
        else:
            self.ok(f"Asset size budget OK: assets={assets_bytes / 1024:.1f} KiB (native lib not yet built)")

    def check_packaging_metadata(self) -> None:
        metainfo = ROOT / "packaging" / "linux" / "io.libreokey.LibreOkey.metainfo.xml"
        if metainfo.is_file():
            try:
                tree = ET.parse(metainfo)
                root = tree.getroot()
                if root.tag != "component":
                    self.fail(f"{metainfo.relative_to(ROOT)} root tag is <{root.tag}>, expected <component>")
                else:
                    self.ok("AppStream metainfo XML validated")
            except ET.ParseError as exc:
                self.fail(f"Invalid AppStream XML in {metainfo.relative_to(ROOT)}: {exc}")

    def run(self) -> int:
        self.check_svgs()
        self.check_audio()
        self.check_credits()
        self.check_translations()
        self.check_res_paths()
        self.check_scenes()
        self.check_rust_gdscript_bridge()
        self.check_size_budgets()
        self.check_packaging_metadata()

        for msg in self.checks_passed:
            print(f"[PASS] {msg}")
        for msg in self.warnings:
            print(f"[WARN] {msg}", file=sys.stderr)
        for msg in self.errors:
            print(f"[FAIL] {msg}", file=sys.stderr)

        if self.errors:
            print(f"\nVerification FAILED with {len(self.errors)} error(s).", file=sys.stderr)
            return 1
        print(f"\nVerification PASSED ({len(self.checks_passed)} checks).")
        return 0


if __name__ == "__main__":
    sys.exit(Verifier().run())
