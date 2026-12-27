# Package architecture

Sigil is organized as a four-package Blood `0.0.23` workspace (`workspace.blood`) with strict capability isolation between pure logic, SQLite persistence, native macOS bridges, and the Metal UI binary.

## Workspace dependency graph

```text
sigil.core (caps: [], fuzzy, trie, decimal, rational)
├── sigil.store (caps: [.Clock, .Fs, .Random, .Stdio], bsqlite, time, image)
├── sigil.macos (caps: [.Fs], ARC C23 FFI: sigil_mac_*)
└── sigil (apps/sigil: ui, ui.tokens, sigil.core, sigil.store, sigil.macos)
```

## Package responsibility and capability matrix

| Package | Path | Capabilities and FFI | Blood dependencies | Responsibility |
| --- | --- | --- | --- | --- |
| `sigil.core` | `pkg/sigil/core` | `caps: []`, no `ffi` | `fuzzy`, `trie`, `decimal`, `rational` | Pure launcher state machine, `@derive(std.SoA)` catalog columns, multi-channel fuzzy ranker with 1-edit typo fallback, frecency and learned terms, inline calculator, emoji catalog |
| `sigil.store` | `pkg/sigil/store` | `caps: [.Clock, .Fs, .Random, .Stdio]` | `sigil.core`, `bsqlite`, `time`, `image` | Encrypted-key SQLite WAL persistence (`0700` dir, `0600` DB), TZif timezone loader, PNG golden pixel diffing |
| `sigil.macos` | `pkg/sigil/macos` | `caps: [.Fs]`, `ffi: symbols: ["sigil_mac_*"]` | `sigil.core` | Sole ARC C23 Objective-C boundary (`-std=c23 -Wall -Wextra -Wshadow -fobjc-arc -Werror`) for app discovery, icons, launching, system actions, appearance, pasteboard, ECB rate fetch, and `NSPanel` Popover styling |
| `sigil` | `apps/sigil` | Binary entry `sigil.main` | `sigil.core`, `sigil.store`, `sigil.macos`, `ui`, `ui.tokens` | Native Metal `FloatingPanel` loop, global `Cmd+Space` hotkey, vertical drag snapping, Carbon Glass dark/light themes, headless screenshot and benchmark runners |

## Native Objective-C bridge (`pkg/sigil/macos/native/`)

All custom Objective-C lives behind `sigil_mac_*` C symbols declared in `pkg/sigil/macos/native/sigil_native.h`. No `.blood` file uses `unsafe`.

| File | Responsibility |
| --- | --- |
| `sigil_apps.m` | Discovers `.app` bundles (depth 3 including `/System/Library/CoreServices/Applications`), enumerates running bundle IDs, rasterizes icons at display backing scale, launches or focuses running apps via `NSRunningApplication`, reveals in Finder, and quits apps |
| `sigil_actions.m` | Runs built-in macOS system actions (Dark Mode, Lock Screen, Sleep, Empty Trash, Volume/Mute, System Settings URLs) and fetches ECB rates from Frankfurter |
| `sigil_clipboard.m` | Writes UTF-8 text to `NSPasteboard` and posts `Cmd+V` with an Accessibility trust prompt when pasting emoji |
| `sigil_sys.m` | Captures frontmost PID, queries appearance and accessibility flags, opens URLs, enforces `0700`/`0600` permissions without following symlinks, manages single-instance handover, wakes the run loop from background workers, and styles `NSPanel` `NSVisualEffectMaterialPopover` plus continuous corner borders |

## Core state machines and verification

| State machine | Location | Invariants verified | Verification method |
| --- | --- | --- | --- |
| `Launcher` | `pkg/sigil/core/launcher.blood` | Selection stays in bounds (`results.len() == 0 => selected == 0`); `Back` unwinds overlays, argument pills, query, and closes cleanly; `ActionPanel` only opens with a valid target | `pkg/verify` `Spec.explore` and `verify.breaks` mutation gates in `launcher_tests.blood` |
| `Search` and `Frecency` | `pkg/sigil/core/search.blood`, `frecency.blood` | Deterministic tie-breaking, ASCII transliteration parity, 1-edit typo fallback, monotonic decay | Property tests and `@budget(max_heap_allocs: 0)` tests in `search_tests.blood` and `frecency_tests.blood` |
| `Calc` | `pkg/sigil/core/calc.blood` | Exact decimal/rational evaluation, NaN-guarded trig casts, TZif offset conversion, EUR-base currency math | Unit tests in `calc_tests.blood` |
| `Store` | `pkg/sigil/store/store.blood` | Schema v6 migrations, WAL durability, history caps (50 queries, 100 calculations), round-trip prefs | TempDir integration tests in `store_tests.blood` |
| `AppState` and `sigil_draw` | `apps/sigil/view.blood`, `main_tests.blood` | Zero `ui.audit_frame_panes` warnings across all screens, WCAG AA contrast across all 4 appearances, synchronous compact/expanded resize | Headless `ui.Window.headless` tests and Retina 2x PNG golden diffing |

## Build and runtime guarantees

- **Zero `unsafe` in Blood:** all FFI calls cross through `extern service` in `pkg/sigil/macos`.
- **System libraries only:** `just otool-check` enforces that release binaries link only `/System/Library/` and `/usr/lib/`.
- **Sanitized C boundary:** `just asan-macos` and `just ubsan-macos` test `pkg/sigil/macos` under AddressSanitizer and UndefinedBehaviorSanitizer.
- **Single-frame idle disarm:** when `scene.wants_frame()` drops from `true` to `false`, `apps/sigil/main.blood` flushes one `.Idle` frame so `CADisplayLink` stops ticking when the panel is static or hidden.
