<p align="center">
	<img src="docs/assets/icon.png" alt="Sigil icon" width="128">
</p>

# Sigil

A bloody fast native launcher for macOS on Apple Silicon. Forged in [Blood](https://github.com/anomalyco/blood).

![Sigil forged obsidian emblem and crimson wordmark](docs/assets/hero.png)

Sigil (`Sigil.app`, `com.sndrgrdn.sigil`) is a standalone Spotlight-style launcher built on Blood `0.0.23` and `pkg/ui` (Metal). Press `Cmd+Space` to summon a `46pt` compact search bar on the display under your pointer, type to expand downward into results, and launch apps, run exact conversions, pick emoji, or trigger macOS system actions without Electron, Node.js, config files, or telemetry.

Sigil requires macOS 15 or later on Apple Silicon (`arm64`).

## Why Sigil

![Sigil manifesto card: stupidly fast launcher for macOS, Metal UI with Carbon Glass and zero unsafe, written in Blood](docs/assets/card.png)

- **Single-frame Metal UI on Carbon Glass.** Sigil renders on `pkg/ui` over native `NSVisualEffectMaterialPopover` with compiled-in obsidian dark (`#141414` to `#0C0C0C`) and warm-porcelain light (`#FBFAF8` to `#F5F4F0`) palettes, concentric radii, and a `1pt` top specular edge. It disarms `CADisplayLink` when idle.
- **Habit-learning fuzzy search.** Installed `.app` bundles, built-in commands, system actions, and web fallbacks live in `@derive(std.SoA)` columns ranked by `pkg/fuzzy`, ASCII transliteration, 1-edit typo fallback, exponential-decay frecency, and learned query terms persisted in SQLite (`pkg/bsqlite`).
- **Exact inline calculator.** Evaluate decimal math (`pkg/decimal`), rational unit ratios (`pkg/rational`), trigonometry, dates, on-demand macOS `/usr/share/zoneinfo` TZif timezones (`3pm tokyo in nyc`), and cached European Central Bank currency rates (`100 eur in usd`).
- **Focused Spotlight scope with zero config.** Apps, Calculator, Emoji & Symbols, macOS System Actions, and Web Search ship compiled in with `Cmd+Space` and no TOML files, no background clipboard polling, and no Settings window.
- **Vertical drag with magnetic snaps.** Drag the header grab zones or empty footer to position Sigil vertically with `14pt` haptic snaps (18%, 28% default, and center) saved in SQLite. Double-click the header to reset.
- **Zero `unsafe` in Blood and verified core.** `sigil.core` declares `caps: []` and proves selection and screen invariants with `pkg/verify`. All native Objective-C sits behind `sigil_mac_*` ARC C23 bridges tested with ASan and UBSan, linking only `/System/Library/` and `/usr/lib/`.

## Screenshots

<p>
	<img alt="Sigil dark Carbon Glass search results" src="docs/assets/screenshots/results.png" width="49%">
	<img alt="Sigil warm-porcelain light search results" src="docs/assets/screenshots/results-light.png" width="49%">
</p>

<p>
	<img alt="Sigil inline calculator converting 100 km to miles" src="docs/assets/screenshots/calc.png" width="49%">
	<img alt="Sigil Actions overlay showing application actions" src="docs/assets/screenshots/actions.png" width="49%">
</p>

<p>
	<img alt="Sigil Emoji and Symbols 8-column picker" src="docs/assets/screenshots/emoji.png" width="49%">
	<img alt="Sigil light inline calculator" src="docs/assets/screenshots/calc-light.png" width="49%">
</p>

## Install

### Homebrew (recommended)

```sh
brew install --cask sndrgrdn/tap/sigil
open -a Sigil
```

### Direct download

Download `Sigil-0.1.0.zip` from [GitHub Releases](https://github.com/sndrgrdn/sigil/releases/latest), unzip it, and drag `Sigil.app` into `/Applications`. Release builds are signed with Developer ID and notarized by Apple.

### Build from source

Install [Blood](https://github.com/anomalyco/blood) (`0.0.23`), Xcode Command Line Tools, and [`just`](https://github.com/casey/just), then build and install the signed bundle:

```sh
git clone https://github.com/sndrgrdn/sigil.git
cd sigil
just install
```

`just install` builds a thin-LTO, profile-guided Apple Silicon release bundle, verifies system-only library linkage, signs `build/Sigil.app`, and installs it into `/Applications/Sigil.app`.

To build locally without installing to `/Applications`:

```sh
just bundle
open build/Sigil.app
```

## Quick start

1. Disable macOS Spotlight's `Cmd+Space` binding in **System Settings > Keyboard > Keyboard Shortcuts > Spotlight** so Sigil can register `Cmd+Space`.
2. Open `Sigil.app`. The compact search bar opens centered on the display under your pointer.
3. Type an app name (`saf`), a conversion (`100 km in mi` or `3pm tokyo in nyc`), `emoji`, or a macOS action (`lock screen`, `toggle dark mode`).
4. Press `Cmd+K` or `Ctrl+K` on any row to open the **Actions** overlay, or drag the header grip (`=`) to position the panel vertically.

Follow [Get started with Sigil](docs/tutorials/getting-started.md) for a full walkthrough.

## Documentation

Read the full documentation set from the [Documentation index](docs/README.md):

- [Get started with Sigil](docs/tutorials/getting-started.md)
- [Daily launcher workflows](docs/how-to/daily-workflows.md)
- [Build, verify, and package Sigil](docs/how-to/build-and-verify.md)
- [Shortcuts, CLI flags, and paths](docs/reference/cli-and-shortcuts.md)
- [Package architecture](docs/architecture/overview.md)
- [Design decisions](docs/explanation/design-decisions.md)
- [Design system](DESIGN.md)
- [Glossary](GLOSSARY.md)
- [Contributor guide](AGENTS.md)

## Identity and paths

| Item | Value |
| --- | --- |
| App bundle | `Sigil.app` (`com.sndrgrdn.sigil`) |
| Global hotkey | `Cmd+Space` |
| Data directory | `~/Library/Application Support/sigil/` (mode `0700`) |
| SQLite store | `~/Library/Application Support/sigil/sigil.db` (mode `0600`, WAL + `fullfsync=ON`) |

## Build and verify

```sh
just verify          # blood check, blood test (47 tests), and blood lint pkg/sigil apps/
just asan-macos      # AddressSanitizer run on pkg/sigil/macos
just ubsan-macos     # UndefinedBehaviorSanitizer run on pkg/sigil/macos
just otool-check     # release build + assert /System/Library/ and /usr/lib/ linkage only
just golden-check    # diff headless Retina 2x renders against tests/goldens/
just bundle-pgo      # PGO + thin-LTO signed build/Sigil.app
just release-gates   # full verification, sanitizers, lockdep, guard, bench, PGO bundle, goldens
```

The default test suite is hermetic and passes without Accessibility permissions, network access, or a visible window. Contributors start with [`AGENTS.md`](AGENTS.md) and [Build, verify, and package Sigil](docs/how-to/build-and-verify.md).
