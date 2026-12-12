# libreokey/pc

Desktop (Linux, Windows, macOS) Godot 4.4+ client for LibreOkey powered by [`libreokey/core`](https://github.com/libreokey/core) (`libreokey-core`, `libreokey-classic`, `libreokey-101`, `libreokey-view`, `libreokey-ai`, `libreokey-tutorial`, `libreokey-protocol`, `libreokey-achievements`, `libreokey-telemetry`) via Rust GDExtension.

## Structure

- `project.godot` — Godot 4.4+ desktop configuration (`GL Compatibility` renderer, autoloads, theme, `tr` default locale)
- `libreokey_core.gdextension` — GDExtension library manifest for Linux (`x86_64`), Windows (`x86_64`), and macOS (`universal`)
- `rust/` — Rust `libreokey_gdext` crate bridging `libreokey-core`, `libreokey-classic`, `libreokey-101`, `libreokey-view`, `libreokey-ai`, `libreokey-tutorial`, `libreokey-protocol`, `libreokey-achievements`, and `libreokey-telemetry` via `LibreOkeyBridge`
- `assets/branding/libreokey.svg` — LibreOkey vector icon
- `assets/portraits/portrait_01.svg`..`portrait_08.svg` — 8 original CC0 player portraits (`< 3 KB` each)
- `assets/audio/*.ogg` — 8 synthesized CC0 Ogg/Vorbis SFX (`tile_select`, `tile_draw`, `tile_discard`, `tile_sort`, `meld_open`, `guard_warn`, `indicator_declare`, `round_win`)
- `assets/CREDITS.md` — CC0 1.0 asset attribution and provenance
- `assets/i18n/translations.csv` — Turkish (`tr`, default) and English (`en`) translation table
- `theme/libreokey_theme.tres` — Eye-friendly deep matte slate UI theme
- `scripts/` — `ThemeManager` (palette, colorblind mode, reduced motion), `I18nManager` (TR/EN runtime switching), `ShortcutManager`, `AudioManager` (SFX pool + volume/mute persisted to `user://settings.cfg`), `OnlineClient` (WebSocket protocol, async PoW auth, ranked REST API, strictly online-only telemetry), `PortraitCatalog`, `WinCelebration`, `TileWidget`, `DiscardZone`, `RackView`, `game_table.gd`, `hotseat_setup.gd`, `hotseat_curtain.gd`, `tutorial_menu.gd`, `tutorial_player.gd`, `shortcuts_overlay.gd`, `online_auth.gd`, `online_lobby.gd`, `ranked_lobby.gd`, `quick_chat_panel.gd`, and `main.gd`
- `scenes/` — `main.tscn`, `game_table.tscn`, `hotseat_setup.tscn`, `hotseat_curtain.tscn`, `win_celebration.tscn`, `tutorial_menu.tscn`, `tutorial_player.tscn`, `shortcuts_overlay.tscn`, `online_auth.tscn`, `online_lobby.tscn`, `ranked_lobby.tscn`, and `quick_chat_panel.tscn`
- `packaging/` — Multi-platform export presets template and packaging scripts for Windows (Inno Setup `.exe`), macOS (`/Applications` `.dmg`), and Linux (`AppImage`, plus optional `.deb`/Arch/RPM packaging definitions)
- `tools/` — `generate_sfx.py`, `verify_project.py`, and `check_bundle_size.sh` (strict `< 50 MiB` release artifact check)
- `.github/workflows/` — `ci.yml` (Rust lint/test/release build + project verification) and `release.yml` (`release-please` + automated Windows `.exe`, macOS `.dmg`, and Linux `.AppImage` builds)

## Building & Running Locally

`libreokey_core.gdextension` maps Godot Editor / debug runs (`godot --path .`) to `rust/target/debug/` and exported release builds to `rust/target/release/`:

```bash
cd rust
cargo fmt --all -- --check
cargo clippy --all-targets -- -D warnings
cargo test
cargo build            # Debug library for running in the Godot Editor (`godot --path .`)
cargo build --release  # Release library for exports & `verify_project.py` size checks
cd ..
python3 tools/verify_project.py
```

Once the debug native library is built, run directly with `godot --path .` (or open `project.godot` in Godot 4.4+). Offline Single-Player AI, Hotseat Pass-and-Play, and Interactive Tutorials work immediately with zero network access; online play connects to a running [`libreokey/server`](https://github.com/libreokey/server) instance. If opened before compiling `rust/`, the landing scene runs in a graceful fallback preview mode.

## Releases (`release-please`)

Releases are automated via [`release-please`](https://github.com/googleapis/release-please-action) in [`.github/workflows/release.yml`](.github/workflows/release.yml) (`release-please-config.json`, `.release-please-manifest.json`, `version.txt`):

1. Merging Conventional Commits (`feat:`, `fix:`, `perf:`, etc.) to `main` automatically opens/updates a Release PR that bumps `version.txt`, `rust/Cargo.toml`, and `CHANGELOG.md`.
2. Merging the Release PR creates the `vX.Y.Z` tag and GitHub Release, then builds and attaches:
   - **Windows:** `LibreOkey-<version>-x86_64-setup.exe` (Inno Setup installer)
   - **macOS:** `LibreOkey-<version>-universal.dmg` (Universal 2 `/Applications` disk image)
   - **Linux:** `LibreOkey-<version>-x86_64.AppImage` (x86_64 AppImage)
   - **Checksums:** `SHA256SUMS.txt`
3. You can also trigger a manual dry-run build from **Actions → Release → Run workflow** (`workflow_dispatch`) to produce all 3 installers as workflow artifacts without creating a GitHub Release.

> **Repository setting required:** Ensure **Settings → Actions → General → Workflow permissions → Allow GitHub Actions to create and approve pull requests** is enabled (or configure a `RELEASE_PLEASE_TOKEN` repository secret).

## License

- **Source code:** Licensed under the **GNU General Public License v3.0 or later** (`GPL-3.0-or-later`). See [`LICENSE`](LICENSE) for the full license text.
- **Visual & audio assets:** Dedicated to the public domain under **CC0 1.0 Universal** (`CC0-1.0`). See [`assets/CREDITS.md`](assets/CREDITS.md) for asset attribution details.
- **Trademarks:** The "LibreOkey" name and branding are not covered by the code license.
