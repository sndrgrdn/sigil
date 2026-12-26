# Sigil Engineering Design Document

- **Status:** Phases 0 through 7 complete (`main`); signed `--lto=thin --pgo` `build/Sigil.app` verified
- **Target platform:** macOS on Apple Silicon (`apple-m1` baseline, M1 through M4+)
- **Toolchain:** Blood `0.0.23`, `pkg/ui` (Metal), `pkg/bsqlite`, `pkg/fuzzy`, `pkg/decimal`, `pkg/rational`, `pkg/time`, `pkg/toml`, `pkg/color`, `pkg/trie`, `pkg/cache`, `pkg/pool`, `pkg/image`, `pkg/walk`, `pkg/watch`, `pkg/verify`, ARC C23 (`clang -std=c23 -Werror`)
- **Last updated:** 2026-12-25

## Reference docs (read before Phase 1)

- [`docs/blood-0.0.23-playbook.md`](../blood-0.0.23-playbook.md): source-verified Blood `0.0.23` language, compiler sharding, `pkg/ui` Metal API, first-party packages, `std`, sanitizers, and `pkg/verify` playbook.
- [`docs/visual-and-motion-design.md`](../visual-and-motion-design.md): Blood Obsidian / Bone Light palette, typography, custom Metal grain shader, and Emil Kowalski + Apple Fluid Interfaces motion rules.

## 1. Context and scope

Sigil (`Sigil.app`, `com.sndrgrdn.sigil`) is a standalone native macOS productivity launcher modeled after `oma-cast` (clean-room Raycast parity).

It delivers single-frame keyboard summoning, habit-learning root search, app and window focusing, built-in macOS system actions, an exact inline calculator, clipboard history, emoji and symbol search, Raycast-compatible script commands, and theme switching without Electron, Node.js, telemetry, or embedded AI.

## 2. Locked architectural decisions

1. **Identity:** `sigil` (`Sigil.app`, `com.sndrgrdn.sigil`, `/Users/sander/Developer/sigil`).
2. **Scope:** Native `oma-cast` parity. No Node.js runtime, no `@raycast/api` React worker host, no telemetry, no embedded AI, no requests to `*.raycast.com`. Includes Raycast-compatible Script Commands (header metadata + argument pills).
3. **UI stack:** Blood `pkg/ui` (Metal), driving `ui.Window` and `ui.Scene` directly in Phase 1 (`FloatingPanel`, `Window.register_hotkey`, `set_visible`, `set_glass`, `set_dock_icon_visible`, `hide_to_app`, `display_at_pointer`, `IconKind.{File,Symbol,Emoji,Prewarm}`, `ui.VList`, `CAP_IME`, `Window.haptic`, `blood_mac_register_material`). Thin ARC C23 Objective-C bridge in `pkg/sigil/macos` only for OS hooks `pkg/ui` does not cover.
4. **Integration:** Strictly standalone macOS. Zero runtime dependency on Carapace or Theme Switcher. App discovery, `NSRunningApplication` + AX window focusing, built-in macOS system actions, and macOS appearance + TOML themes.

## 3. Design principles (six lenses)

- **Single source of truth:** Catalog entries, selection bounds, and active screen live in `sigil.core.Launcher`. Views render derived snapshots from `Launcher`.
- **Functional core, imperative shell:** `sigil.core` takes `Input` values and returns `Vec<Effect>` data with `caps: []`. `apps/sigil`, `sigil.store`, and `sigil.macos` perform I/O, persistence, window management, and OS calls at the edges.
- **Make illegal states unrepresentable:** Screens, entry kinds, inputs, effects, and errors are closed enums with exhaustive `match`. `Launcher.check_invariants` proves selection bounds hold across all transitions.
- **Declarative replace over incremental mutation:** `Launcher.replace_entries` replaces the active entry list atomically and clamps selection, eliminating stale diff bugs across catalog refreshes.
- **Orthogonality:** Search matching, frecency/alias ranking, action definitions, UI rendering, storage, and macOS OS hooks sit along independent axes.
- **Encapsulation:** `sigil.store` hides SQLite schema, WAL, FTS5, and blob paths. `sigil.macos` hides Objective-C, `NSPasteboard`, `AXUIElement`, and `posix_spawn`. `sigil.core` hides ranking math, calculator evaluation, and state transitions.

## 4. Package DAG and capability matrix

| Package | Path | `caps` / `ffi` | Planned Blood deps | Responsibility |
| --- | --- | --- | --- | --- |
| `sigil.core` | `pkg/sigil/core` | `caps: []`, no `ffi` | `toml`, `fuzzy`, `decimal`, `rational`, `trie`, `color`, `regex`, `verify` (test) | Pure functional core: `Launcher`, `@derive(std.SoA)` hot catalog columns, Raycast multi-channel ranker + 1-edit typo fallback, exact calculator, script header parser, TOML config + comment-preserving edit |
| `sigil.store` | `pkg/sigil/store` | `caps: [.Clock, .Fs, .Stdio]` | `sigil.core`, `bsqlite`, `cache`, `pool`, `image`, `time` | Private SQLite WAL + FTS5 database (`0700` dir, `0600` files, `open_rw_trusted_with_key`, `fullfsync=ON`, `set_clock_wall_ns`), content-addressed blob storage, `TinyLfu` thumbnail cache, `AtomicFile.commit_durable_staged` |
| `sigil.macos` | `pkg/sigil/macos` | `caps: [.Env]`, `ffi: symbols: ["sigil_mac_*"]` | `sigil.core`, `walk` (Phase 1), `watch` (Phase 5) | Sole ARC C23 Objective-C boundary: monotonic clock, pre-show frontmost PID capture (for `hide_to_app`), `NSRunningApplication` + AX window raise, `NSPasteboard` watcher/writer, `posix_spawn` (`CLOEXEC_DEFAULT`) script runner, `NSAppearance` observer, `SMAppService` login item, `blood_mac_register_material` grain shader registration |
| `sigil` | `apps/sigil` | Binary root (`ffi: Ffi { symbols: [] }`) | `sigil.core`, `sigil.store`, `sigil.macos` (`allow_ffi: true`), `ui` (`allow_ffi: true`, `allow_callbacks: ["blood_ui_live_relayout_cb"]`), `ui.tokens`, `motion`, `image` | Metal launcher app: direct `ui.Window` + `ui.Scene` loop (`step_host_with`, active disarm on idle), `FloatingPanel`, `Window.register_hotkey`, `ui.VList`, `ui.kit` widgets, Blood Obsidian/Bone Light themes, headless UI tests |

```text
sigil.core (caps: [], toml, fuzzy, decimal, rational, trie, color, regex)
├── sigil.store (bsqlite WAL/FTS5, cache, pool, image, time)
├── sigil.macos (ARC C23 FFI: sigil_mac_*, walk, watch)
└── apps/sigil (+ ui, ui.tokens, motion, image, store, macos)
```

## 5. Core state machines and verification plan

| Machine | Location | Key invariants | Proof strategy |
| --- | --- | --- | --- |
| `Launcher` | `sigil.core` | `entries.len() == 0 => selected == 0`; `selected < entries.len()`; `Back` from `Root` closes | `pkg/verify` `Spec.explore` + `verify.breaks` + `@budget(max_heap_allocs: 0)` selection nav |
| `ActionPanel` (Phase 2) | `sigil.core` | Opens only with valid target entry; closes cleanly on `Escape` or execute; never blocks input | `Spec.explore` + `liveness_of` + `verify.breaks` |
| `SearchPipeline` (Phase 1) | `sigil.core` | Deterministic ordering; transliteration parity; empty query returns suggestions | `verify.property` / `compare` + `@budget` query target |
| `ClipboardStore` (Phase 4) | `sigil.store` | Concealed/transient types dropped; self-write 5 s hash window deduplicates; pins survive pruning | TempDir integration tests + FTS5 + fault tests |
| `ScriptRunner` (Phase 5) | `sigil.macos` | User input travels on stdin only (never `argv`); `CLOEXEC_DEFAULT` set; `<= 2 MiB` enforced | ASan/UBSan + argv inspection tests |
| `WindowHost` (Phase 1) | `apps/sigil` | Warm hidden panel shows in one frame; `FocusReturn` restores pre-show PID; `CADisplayLink` disarms on idle | `ui.Window.headless` + `ui.audit_frame_panes` + `ui.lint_contrast` |

Note: `explore_dpor` does not exist in Blood `0.0.23`. Concurrency verification uses `verify.spec` models (`explore`, `fold`, `liveness_of`, `refine_out`, `linearizable`), `Tasks.Deterministic` on `--engine vm`, `BLOOD_RT_LOCKDEP=strict`, and `--tsan`.

## 6. Phased build roadmap

### Phase 0: Workspace scaffold and deep docs (complete)

- 4-package workspace (`sigil.core`, `sigil.store`, `sigil.macos`, `apps/sigil`), `blood-lint.json` (`{"lexicon": true}`), `Justfile`, `AGENTS.md`, `GLOSSARY.md`.
- Source-verified Blood `0.0.23` playbook and Blood Obsidian / Emil / Apple motion design spec.
- Minimal `Launcher` state machine with `pkg/verify` exploration and `@budget(max_heap_allocs: 0)` selection test.
- `sigil.store` bootstrap creating `meta` with `schema_version = 1` via `bsqlite`.
- `sigil.macos` ARC C23 bridge stub exposing `uptime_ns()`.
- `apps/sigil` runnable `pkg/ui` app with headless `ui.Window.headless` test.
- **Accept:** `blood pkg lock`, `blood check`, `blood test`, `blood lint pkg/sigil apps/`, `blood test --asan pkg/sigil/macos`, `blood build sigil.main --dev -o build/sigil`, and `otool -L build/sigil` all pass.

### Phase 1: Vertical slice (summon, search, launch)

- Direct `ui.Window` + `ui.Scene` warm `FloatingPanel` loop (`step_host_with`, active disarm when `wants_frame()` flips `true -> false`, `set_dock_icon_visible(false)`, `Window.display_at_pointer()`, bottom-left Cocoa origin math, `std.mem.trim_heap()` on hide).
- Built-in `Window.register_hotkey` (`Option+Space`, macOS virtual key `49`, `EV_HOTKEY`) requiring zero Accessibility permission to summon Sigil.
- Pre-show frontmost PID capture in `sigil.macos` passed to `Window.hide_to_app(prev_pid)`.
- `Window.set_glass(GlassKnobs)` (hides opaque `content_bg`) + custom obsidian film-grain Metal material shader (`blood_mac_register_material`, slot 1).
- `.app` scanner via `pkg/walk.RawWalk` (`getattrlistbulk`) + native `IconKind.{File, Symbol, Emoji, Prewarm}` Metal atlas.
- `@derive(std.SoA)` hot catalog columns, `pkg/fuzzy.Matcher` wrapped in clean-room Raycast multi-channel ranker + transliteration + 1-edit Damerau-Levenshtein typo fallback.
- Launch or focus existing window (`NSRunningApplication` + AX raise); `Shift+Return` opens a new instance.
- Emil zero-animation keyboard discipline (`Style.snap_children: true` on filtered list) + `ui.VList` with sticky section headers + `ui.audit_frame_panes` and `ui.lint_contrast` tests.
- **Accept:** Press `Option+Space` to show the warm obsidian glass panel over any Space, type a fuzzy or 1-typo query, see native app icons immediately, press `Return` to focus/launch, press `Esc` to hide and restore prior focus.

### Phase 2: Learning, personalization, and actions

- `bsqlite.Database.open_rw_trusted_with_key(path, std.crypto.SipKey.random())` with `PRAGMA journal_mode=WAL`, `PRAGMA fullfsync=ON`, and `db.set_clock_wall_ns(...)` before timestamp queries (`0700` dir, `0600` DB).
- Frecency scoring, learned search terms (`ff` -> Firefox), aliases via `pkg/trie.RadixMap`, pinned favorites, hidden commands, and search history.
- Root sections: Favorites, Suggestions, Commands, Applications (`ui.VList` sticky headers).
- `Ctrl+K` Action Panel (`ui.kit.menu_with` + `popover`, origin-anchored, `< 150 ms` `SNAP` ease-out, immediately interruptible), `Ctrl+1..9` quick picks, `Ctrl+P` scope filter with Blood crimson mono stamps, `Up` search history, confirmation modal (`ui.kit.dialog`), footer toasts (`ui.kit.toast_stack`, `Ctrl+T` undo/copy error), web fallbacks with Tab argument pills.
- **Accept:** Repeated selections and typed prefixes promote entries across restarts; `Ctrl+K`, aliases, pins, hiding with Undo, and web fallback pills work end to end.

### Phase 3: Built-in macOS system actions and exact calculator

- Built-in system commands with breadcrumbs: Dark Mode toggle, Lock Screen, Sleep, Empty Trash, Volume/Mute, Audio Output, Bluetooth/Wi-Fi, System Settings panes.
- Exact Calculator engine combining `pkg/decimal` (96-bit base-10, 7 rounding modes), `pkg/rational` (exact unit conversion factors spilling to `BigInt`), `std.f64` (1216-bit Payne-Hanek trig with `deg` mode and `is_nan()` guards before `clamp`/casts), `std.time` checked date arithmetic, and `pkg/time` TZif timezones (`"3pm Tokyo in NYC"`).
- Display calculator answers in `FACE_TABULAR_MONO (6)` with copy-on-`Return` + `Window.haptic` confirmation + Calculator History screen.
- **Accept:** Exact decimals, fractions, unit conversions, trig, and timezone queries evaluate cleanly without jitter or NaN traps.

### Phase 4: Clipboard history

- `NSPasteboard` change-count watcher in `sigil.macos` skipping concealed/transient/password-manager types and self-writes in a 5 s hash window.
- Deduplicated `bsqlite` + FTS5 full-text search (`unicode61`) + content-addressed blob storage (`>= 30 KiB` text and images).
- Retention pruning (`P1W` default + 1000-unpinned cap, pins preserved, orphan blobs cleaned).
- `pkg/color` zero-alloc `parse_{hex,rgb,oklch}` color swatches; `pkg/cache` (`TinyLfu`) + `pkg/image` thumbnail cache.
- 40/60 list/detail UI (`65ch` preview max width, relative timestamps switching to absolute after 7 days), type filter (`Ctrl+P`), Paste (`Return` via `hide_to_app` + `CGEvent` Cmd+V), Copy (`Ctrl+Return`), Pin, Delete, Delete All (confirmed).
- **Accept:** Concealed copies never enter history; FTS5 finds past items instantaneously; large text and images persist across restarts; `Return` pastes into the previous app.

### Phase 5: Emoji & Symbols and Script Commands

- Bundled Emoji & Symbols dataset rendered with native `IconKind.Emoji` atlas, searchable view, recent usage, and skin-tone preference.
- Raycast-compatible Script Commands scanner (`~/.config/sigil/script-commands`, executable, `<= 2 MiB`, first 60 lines header metadata).
- Hot reload via `pkg/watch` (`FSEvents` on parent dirs, `gitignore: false`, worker -> `Channel` + `Window.post_event`, draining `take_overflow`).
- Text, password, and dropdown argument pills; `posix_spawn` with `CLOEXEC_DEFAULT` and user text on stdin only (never `argv`); `silent`, `compact`, and `fullOutput` modes with toast/HUD feedback.
- **Accept:** Editing scripts hot-reloads cleanly; scripts with arguments execute safely with stdin delivery and zero argv leakage.

### Phase 6: Themes, config, and settings

- TOML config at `~/.config/sigil/config.toml` with comment-preserving edits (`pkg/toml/edit.blood`) persisted via `std.sys.AtomicFile.commit_durable_staged`.
- Live `NSAppearance` polarity observer updating Blood Obsidian / Bone Light themes (always re-calling `Window.set_glass` with updated `GlassAppearance`).
- Curated built-in themes + Switch Theme command + live reload + Reduce Motion / Reduce Transparency / Increase Contrast wiring.
- Settings screen: global hotkey, re-enable disabled commands, clipboard retention and excluded apps, web fallback URLs, login item via `SMAppService`.
- **Accept:** Switching macOS appearance or theme updates Sigil live without restart; settings edits preserve TOML comments and apply immediately.

### Phase 7: Packaging, polish, and performance gates

- `scripts/bundle.sh` producing signed `Sigil.app` (`LSUIElement = true`, `LSEnvironment -> MallocLargeCache = "0"`, `NSSupportsAutomaticGraphicsSwitching = true`, atomic `ditto` staging).
- `Justfile` `bundle` and `install` targets.
- Release build with `--lto thin` (benchmark `--lto full`) and two-step `--pgo` (`generate` -> `llvm-profdata merge` -> `use`).
- Gates: `otool -L` system libraries only, `just asan-macos`, `just ubsan-macos`, `just lockdep-test`, `just guard-test`, `blood profile --static --prove --alloc --heap-live --mca --compare`, `Window.screenshot` + `pkg/image.diff` visual goldens.
- Latency targets: `< 16 ms` single-frame open, `< 1 ms` root-search query.
- **Accept:** Installed `Sigil.app` passes signature, linkage, sanitizer, lockdep, lint, visual golden, and latency targets.

## 7. Security and privacy invariants

- **No user text in `argv`:** Queries, clipboard payloads, calculator expressions, and script arguments travel via stdin or in-process calls.
- **Private on-disk permissions:** Data directory `0700`, SQLite DB and blob files `0600`.
- **Concealed pasteboard filtering:** Ignore `org.nspasteboard.ConcealedType`, `org.nspasteboard.TransientType`, `org.nspasteboard.AutoGeneratedType`, and `com.agilebits.onepassword`.
- **Zero telemetry and zero Raycast cloud calls:** No analytics, crash reporters, or requests to `*.raycast.com`.
- **Memory safety:** Zero `unsafe` in `.blood`, ARC C23 with `-Werror` in `sigil.macos/native`, ASan, UBSan, `BLOOD_RT_LOCKDEP=strict`, and `--guard=underflow` verification.
