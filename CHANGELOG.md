# Changelog

## 0.1.0

Initial public release of Sigil, a standalone native macOS Spotlight-style launcher written in Blood `0.0.23`.

### Highlights

- **Single-frame Metal UI on Carbon Glass:** Compiled-in obsidian dark (`#141414` to `#0C0C0C`) and warm-porcelain light (`#FBFAF8` to `#F5F4F0`) palettes over native `NSVisualEffectMaterialPopover`, concentric radii, a `1pt` top specular edge, and idle `CADisplayLink` disarm.
- **Habit-learning fuzzy search:** Indexes installed `.app` bundles, built-in commands, macOS system actions, and web fallbacks into `@derive(std.SoA)` columns with `pkg/fuzzy`, ASCII transliteration, 1-edit typo fallback, exponential-decay frecency, and learned query terms persisted in SQLite (`pkg/bsqlite` WAL + `fullfsync=ON`).
- **Exact inline calculator:** Evaluates decimal arithmetic (`pkg/decimal`), rational unit conversions (`pkg/rational`), trigonometry, date math, on-demand `/usr/share/zoneinfo` TZif timezones, and user-triggered cached European Central Bank currency rates from Frankfurter.
- **Emoji & Symbols picker:** 8-column keyboard-driven grid with category filtering, skin-tone cycling, and paste-to-previous-app support.
- **Focused Spotlight UX:** Compiled-in `Cmd+Space` global hotkey with zero config files, `Cmd+K` Actions overlay, confirmation dialogs for destructive actions, vertical panel dragging with `14pt` haptic magnetic snaps, and full trackpad/wheel scroll support.
- **Verified Apple Silicon release:** Zero `unsafe` in Blood, pure `sigil.core` (`caps: []`), ARC C23 Objective-C bridges tested with ASan and UBSan, thin-LTO + PGO optimization, system-only library linkage, Developer ID signing, and Apple notarization.
