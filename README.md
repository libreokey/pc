# libreokey/pc

Desktop (Linux, Windows, macOS) Godot 4.4 client for LibreOkey powered by [`libreokey/core`](https://github.com/libreokey/core) (`libreokey-core`, `libreokey-classic`, `libreokey-101`) via Rust GDExtension.

## Structure

- `project.godot` — Godot 4.4 desktop configuration (`GL Compatibility` renderer, autoloads, theme, `tr` default locale)
- `libreokey_core.gdextension` — GDExtension library manifest for Linux (`x86_64`), Windows (`x86_64`), and macOS (`universal`)
- `rust/` — Rust `libreokey_gdext` crate bridging `libreokey-core`, `libreokey-classic`, and `libreokey-101` via `LibreOkeyBridge`
- `assets/branding/libreokey.svg` — LibreOkey vector icon
- `assets/i18n/translations.csv` — Turkish (`tr`, default) and English (`en`) translation table
- `theme/libreokey_theme.tres` — Eye-friendly deep matte slate UI theme
- `scripts/` — `ThemeManager` (palette + colorblind mode), `I18nManager` (TR/EN runtime switching), `ShortcutManager` (keycap badges + 101 move guard settings), `TileWidget`, `DiscardZone`, `RackView`, `game_table.gd`, `shortcuts_overlay.gd`, and `main.gd`
- `scenes/main.tscn` — Landing shell with branding, palette/colorblind preview, live `LibreOkeyBridge` status, and 2D Game Table launcher (Klasik / 101 Katlamasız / 101 Katlamalı × Tekli 4p / 2v2 Ortili)
- `scenes/game_table.tscn` — 2D felt-green Okey table with 2-row drag-and-drop Istaka (`2×14` / `2×15`), 2v2 partner badge, 101 opened melds & configurable `işler taş` move guard (`warn` / `block` / `off`), and full keyboard shortcuts (`←/→`, `Shift+←/→`, `D`, `Shift+D`, `Space/Enter`, `S`, `C`, `H`, `?`)
- `scenes/shortcuts_overlay.tscn` — `?` keyboard shortcuts reference overlay

## Building the Rust GDExtension

```bash
cd rust
cargo test
cargo build --release
```

Open `project.godot` in Godot 4.4+ once the native library is built. If opened before compiling `rust/`, the landing scene runs in a graceful fallback preview mode.
