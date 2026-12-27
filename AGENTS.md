# Sigil (Blood)

Standalone native macOS Spotlight-style launcher written in Blood `0.0.23` on `pkg/ui` (Metal), `pkg/bsqlite`, `pkg/fuzzy`, `pkg/decimal`, `pkg/rational`, `pkg/trie`, `pkg/verify`, and an ARC C23 Objective-C bridge (`pkg/sigil/macos/native/*.m`).

## Read the domain first

- Read [`DESIGN.md`](DESIGN.md) for the compiled-in Carbon Glass obsidian dark and warm-porcelain light palettes, concentric radii, typography, and `pkg/ui` invariants.
- Read [`docs/architecture/overview.md`](docs/architecture/overview.md) for the four-package DAG, capability boundaries, state machines, and verification checks.
- Read [`docs/blood-0.0.23-playbook.md`](docs/blood-0.0.23-playbook.md) for source-verified Blood `0.0.23` language, `pkg/ui`, packages, `std`, sanitizers, and `pkg/verify` details.
- Log every verified Blood compiler, `std`, first-party `pkg/*`, linter, or doc-vs-implementation bug in [`docs/blood-upstream-bugs.md`](docs/blood-upstream-bugs.md).
- Use canonical vocabulary from [`GLOSSARY.md`](GLOSSARY.md). Avoid every `_Avoid_` term.
- Run `blood guide` for syntax and laws, `blood guide std` for stdlib signatures, and `blood guide list` for all topics.

## Enforce rules at the highest layer

1. **Types, effects, and manifests:** Keep `sigil.core` pure (`caps: []`, zero `ffi`). Keep `sigil.store` scoped to `bsqlite`, `time`, and `image` (`caps: [.Clock, .Fs, .Random, .Stdio]`). Keep all custom Objective-C in `pkg/sigil/macos/native/*.m` (`symbols: ["sigil_mac_*"]`, `-std=c23 -Wall -Wextra -Wshadow -fobjc-arc -Werror`). Write zero `unsafe` in `.blood`.
2. **Explicit state machines:** Model screens, action panel, confirmation, and effects as closed `enum`s with exhaustive `match` and `Launcher.check_invariants`.
3. **Lean compiled-in scope:** Keep Sigil focused on Apps, Calculator (arithmetic, units, dates, timezones, currency), Emoji & Symbols, macOS System Actions, and Web Search. Keep the global shortcut (`Cmd+Space`), web fallback URLs, and dark/light palettes compiled directly into the app with no config file or Settings screen.
4. **Security and storage invariants:** Create data directories with mode `0700` and SQLite files with mode `0600` using `O_NOFOLLOW`. Open `bsqlite` with `open_rw_trusted_with_key` and `PRAGMA fullfsync=ON`. Make zero network requests except explicit user-triggered ECB currency refreshes from Frankfurter.
5. **UI craft and static gates:** Keep `blood-lint.json` at `{"lexicon": true}`. Release binaries must link only `/System/Library/` and `/usr/lib/` (`just otool-check`). Gate UI frames with `ui.audit_frame_panes`, WCAG AA contrast assertions, and Retina 2x PNG golden diffs (`just golden-check`). Test `pkg/sigil/macos` with `just asan-macos` and `just ubsan-macos`.

## Verified Blood `0.0.23` landmines

- **`bsqlite` stopped clock:** The SQL clock stays at `2026-12-15 16:00:00 UTC` until you call `db.set_clock_wall_ns(std.sys.Clock.wall().ns)`.
- **`FloatingPanel` opaque backing:** `content_bg` stays opaque behind Metal until `Window.set_glass` is called with `glass_opacity > 0.002` or `frost_opacity > 0.002`. Re-apply `style_panel_border` after resizing or toggling dark mode.
- **Synchronous `Scene` resize:** When toggling between `COMPACT_H` (`46pt`) and `PANEL_H` (`432pt`), call `scene.input_with(mut s, ui.Input.Resize { width: PANEL_W, height: want }, ...)` alongside `sh.set_logical_size` so layout updates in the same turn.
- **`v.field` placeholder tinting:** `pkg/ui` paints placeholder text with `Style.color`. Switch between `ss.search_empty` (`t.faint`) when empty and `ss.search` (`t.primary`) once text is present.
- **SF Symbol tinting:** Always pass `ui.IconTint.Color { color: ... }` to `v.system_symbol`, never `.StyleInk`.
- **`QUAD_GRADIENT` border/shadow separation:** `Style.gradient` ignores `Style.border` and `Style.shadow_*`. Separate root `frame` clipping from `bg_grad`, and keep `bg: .Some(t.overlay)` on shadowed floating cards (`ap_card`, `cf_card`).
- **`CADisplayLink` active disarm:** When `scene.wants_frame()` flips `true -> false`, flush one final `.Idle` frame with `active = false`.
- **Cocoa coordinates:** `Window.display_at_pointer()`, `panel_origin`, and `set_panel_origin` use bottom-left Cocoa coordinates on macOS.
- **`std.f64` guards:** Guard `is_nan()` before `f64.clamp` and before integer casts.
- **Ownership and style:** Mark exports `pub`, hidden items and test helpers `priv`. Write `//` and `///` comments only (`/* */` is refused). Omit trailing `;`. Do not put `@budget` on exported cross-unit leaves. Use zero em dashes in prose, comments, and docs.
