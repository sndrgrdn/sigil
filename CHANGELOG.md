# Changelog

## 0.2.1

Live application auto-discovery via macOS FSEvents, verified catalog synchronization, and Developer ID default signing for local installs.

### Highlights

- **Live app auto-discovery:** Added an `FSEvents`-backed `AppWatcher` in `sigil.macos` watching `/Applications`, `/System/Applications`, `/System/Library/CoreServices/Applications`, and `~/Applications` (sharing one canonical root list with the scanner) so newly installed, renamed, or removed `.app` bundles appear automatically without restarting Sigil.
- **Background rescanning without UI churn:** Runs scans on the background worker thread, sorts snapshots deterministically, suppresses unchanged rescans (such as `.DS_Store` writes), defers catalog replacement while `ActionPanel`, `ArgumentPill`, or `Confirm` is active, and invalidates stale GPU app icons when entries change.
- **Verified `CatalogSync` state machine:** Extracted catalog synchronization into pure `sigil.core` (`caps: []`) with `pkg/verify` safety exploration, temporal convergence liveness (`BehindDisk ~> Converged`), and mutation gates catching lost mid-scan updates and overlay clobbering.
- **Local install signing parity:** Updated `scripts/bundle.sh` to auto-detect the installed `Developer ID Application` certificate and derive `BUILD` from commit count so local `just install` builds preserve Team ID and macOS Accessibility trust.

## 0.2.0

Direct global app-launch shortcuts, Caps Lock Hyper Key, and Accessibility onboarding.

### Highlights

- **Caps Lock Hyper Key:** Claims `Caps Lock -> F18` via IOKit `UserKeyMapping` and translates holds to `Ctrl+Opt+Cmd` (`Hyper`, preserving independent `Shift`) inside a unified `kCGHIDEventTap` with sleep/wake refresh and clean shutdown restoration.
- **Direct app-launch shortcuts:** Compiled-in `Hyper+Return`, `Hyper+Shift+\`, `A`, `B`, `E`, `G`, `M`, `Return`, `X`, and `Y` bindings dispatch on a dedicated serial worker queue while keeping `Cmd+Space` on Carbon hotkey registration.
- **Cold-launch bundle activation:** Upgraded `sigil_mac_launch_or_focus` with layer-0 onscreen window checks, unhide, and `URLForApplicationWithBundleIdentifier` + `openApplicationAtURL` so bundle-ID shortcuts cold-launch apps and Helium PWAs cleanly, and excluded `com.sndrgrdn.sigil` from self-indexing.
- **Accessibility onboarding:** Added an **Accessibility Settings** system action and an interactive **Grant** (`Ctrl+T` or click) chip on the `Hyper Key needs Accessibility` footer toast that opens **Privacy & Security > Accessibility** directly and auto-activates the Hyper Key tap within 500ms once granted.

## 0.1.0

Initial public release of Sigil, a standalone native macOS Spotlight-style launcher written in Blood `0.0.23`.

### Highlights

- **Single-frame Metal UI on Carbon Glass:** Compiled-in obsidian dark (`#141414` to `#0C0C0C`) and warm-porcelain light (`#FBFAF8` to `#F5F4F0`) palettes over native `NSVisualEffectMaterialPopover`, concentric radii, a `1pt` top specular edge, and idle `CADisplayLink` disarm.
- **Habit-learning fuzzy search:** Indexes installed `.app` bundles, built-in commands, macOS system actions, and web fallbacks into `@derive(std.SoA)` columns with `pkg/fuzzy`, ASCII transliteration, 1-edit typo fallback, exponential-decay frecency, and learned query terms persisted in SQLite (`pkg/bsqlite` WAL + `fullfsync=ON`).
- **Exact inline calculator:** Evaluates decimal arithmetic (`pkg/decimal`), rational unit conversions (`pkg/rational`), trigonometry, date math, on-demand `/usr/share/zoneinfo` TZif timezones, and user-triggered cached European Central Bank currency rates from Frankfurter.
- **Emoji & Symbols picker:** 8-column keyboard-driven grid with category filtering, skin-tone cycling, and paste-to-previous-app support.
- **Focused Spotlight UX:** Compiled-in `Cmd+Space` global hotkey with zero config files, `Cmd+K` Actions overlay, confirmation dialogs for destructive actions, vertical panel dragging with `14pt` haptic magnetic snaps, and full trackpad/wheel scroll support.
- **Verified Apple Silicon release:** Zero `unsafe` in Blood, pure `sigil.core` (`caps: []`), ARC C23 Objective-C bridges tested with ASan and UBSan, thin-LTO + PGO optimization, system-only library linkage, Developer ID signing, and Apple notarization.
