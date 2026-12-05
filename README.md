# libreokey/pc

Desktop (Linux, Windows, macOS) Godot 4.4 client for LibreOkey powered by [`libreokey/core`](https://github.com/libreokey/core) via Rust GDExtension.

## Structure

- `project.godot` — Godot 4.4 desktop configuration (`GL Compatibility` renderer, autoloads, theme, `tr` default locale)
- `libreokey_core.gdextension` — GDExtension library manifest for Linux (`x86_64`), Windows (`x86_64`), and macOS (`universal`)
- `rust/` — Rust `libreokey_gdext` crate bridging `libreokey-core` via `LibreOkeyBridge`
- `assets/branding/libreokey.svg` — LibreOkey vector icon
- `assets/i18n/translations.csv` — Turkish (`tr`, default) and English (`en`) translation table
- `theme/libreokey_theme.tres` — Eye-friendly deep matte slate UI theme
- `scripts/` — `ThemeManager` (palette + colorblind mode), `I18nManager` (TR/EN runtime switching), and `main.gd`
- `scenes/main.tscn` — Landing scene with branding, palette/colorblind preview, and live `LibreOkeyBridge` status

## Building the Rust GDExtension

```bash
cd rust
cargo test
cargo build --release
```

Open `project.godot` in Godot 4.4+ once the native library is built. If opened before compiling `rust/`, the main scene runs in a graceful fallback preview mode.
