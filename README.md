# libreokey/pc

Desktop (Linux, Windows, macOS) Godot 4.4 client for LibreOkey powered by [`libreokey/core`](https://github.com/libreokey/core) (`libreokey-core`, `libreokey-classic`, `libreokey-101`, `libreokey-view`, `libreokey-ai`, `libreokey-tutorial`) via Rust GDExtension.

## Structure

- `project.godot` — Godot 4.4 desktop configuration (`GL Compatibility` renderer, autoloads, theme, `tr` default locale)
- `libreokey_core.gdextension` — GDExtension library manifest for Linux (`x86_64`), Windows (`x86_64`), and macOS (`universal`)
- `rust/` — Rust `libreokey_gdext` crate bridging `libreokey-core`, `libreokey-classic`, `libreokey-101`, `libreokey-view`, `libreokey-ai`, and `libreokey-tutorial` via `LibreOkeyBridge`
- `assets/branding/libreokey.svg` — LibreOkey vector icon
- `assets/portraits/portrait_01.svg`..`portrait_08.svg` — 8 original CC0 player portraits (`< 3 KB` each)
- `assets/audio/*.ogg` — 8 synthesized CC0 Ogg/Vorbis SFX (`tile_select`, `tile_draw`, `tile_discard`, `tile_sort`, `meld_open`, `guard_warn`, `indicator_declare`, `round_win`)
- `assets/CREDITS.md` — CC0 1.0 asset attribution and provenance
- `assets/i18n/translations.csv` — Turkish (`tr`, default) and English (`en`) translation table
- `theme/libreokey_theme.tres` — Eye-friendly deep matte slate UI theme
- `scripts/` — `ThemeManager` (palette, colorblind mode, reduced motion), `I18nManager` (TR/EN runtime switching), `ShortcutManager`, `AudioManager` (SFX pool + volume/mute persisted to `user://settings.cfg`), `PortraitCatalog`, `WinCelebration`, `TileWidget`, `DiscardZone`, `RackView`, `game_table.gd`, `hotseat_setup.gd`, `hotseat_curtain.gd`, `tutorial_menu.gd`, `tutorial_player.gd`, `shortcuts_overlay.gd`, and `main.gd`
- `scenes/` — `main.tscn`, `game_table.tscn`, `hotseat_setup.tscn`, `hotseat_curtain.tscn`, `win_celebration.tscn`, `tutorial_menu.tscn`, `tutorial_player.tscn`, and `shortcuts_overlay.tscn`
- `packaging/` — Multi-platform export presets template and packaging scripts for Linux (`AppImage`, `.deb`, Arch `.pkg.tar.zst`, Fedora `.rpm`), Windows (Inno Setup `.exe`), and macOS (`/Applications` `.dmg`)
- `tools/` — `generate_sfx.py`, `verify_project.py`, and `check_bundle_size.sh` (strict `< 50 MiB` release artifact check)
- `.github/workflows/` — `ci.yml` (Rust lint/test/release build + project verification) and `release.yml` (6-target multi-platform release pipeline)

## Building & Verifying

```bash
cd rust
cargo fmt --all -- --check
cargo clippy --all-targets -- -D warnings
cargo test
cargo build --release
cd ..
python3 tools/verify_project.py
```

Open `project.godot` in Godot 4.4+ once the native library is built. If opened before compiling `rust/`, the landing scene runs in a graceful fallback preview mode.
