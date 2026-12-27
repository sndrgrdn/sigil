# Design decisions

This page explains the architectural and product choices behind Sigil.

## Functional core and imperative shell

`sigil.core` declares `caps: []` and zero FFI symbols. Every user action enters `Launcher.step(input, now_ms)` and returns a `Vec<Effect>` describing OS or storage work (`ShowWindow`, `LaunchApp`, `CopyToClipboard`, `SaveFrecency`, `RefreshCurrencyRates`).

Keeping the core pure makes the entire launcher deterministic. The test suite runs `pkg/verify` state-space exploration and mutation gates over `Launcher` without opening windows, touching SQLite, or querying macOS services.

## Compiled-in defaults instead of config files

Sigil compiles its global shortcut (`Cmd+Space`), web search templates (Google, DuckDuckGo, GitHub), and dark/light palettes directly into the binary. There is no TOML configuration file, no theme switcher, and no Settings screen.

Because Sigil builds from source in seconds with `blood`, changing a shortcut or adding a web fallback is a direct edit in `apps/sigil/main.blood` or `pkg/sigil/core/catalog.blood`. Removing runtime config parsing eliminates file watchers, schema migration of user dotfiles, and stale-config bugs where an old file silently overrides a compiled default.

## Lean Spotlight scope

Sigil focuses on five high-frequency workflows: launching and switching apps, inline math and conversions, emoji and symbol lookup, macOS system actions, and quick web searches.

Sigil excludes clipboard history polling, snippet expansion, and local script runners. Avoiding continuous pasteboard polling keeps background CPU usage near zero and keeps sensitive clipboard data off disk.

## Exact calculator arithmetic

Inline calculations avoid IEEE 754 binary floating-point drift where users notice it:

- Decimal arithmetic uses `pkg/decimal` (base-10 fixed-precision decimals) so `0.1 + 0.2` produces `0.3`.
- Unit conversion factors use `pkg/rational` for exact ratios before final formatting.
- Trigonometry uses `std.f64` with explicit `is_nan()` checks before clamping or integer casts.
- Timezone queries read macOS's native `/usr/share/zoneinfo` TZif files on demand so daylight saving rules stay current with the OS.
- Currency queries use cached European Central Bank rates from Frankfurter and never block typing on network I/O; refreshes run on an explicit background worker channel only when you invoke **Refresh Currency Rates**.

## Carbon Glass on native macOS Metal

Sigil matches the compiled-in obsidian dark (`#141414` to `#0C0C0C` with `#EDECE7` warm bone ink) and warm-porcelain light (`#FBFAF8` to `#F5F4F0` with `#141414` ink) Carbon Glass visual language, rationing crimson (`#DC1F3A` / `#FF5C6E` dark, `#C81933` / `#C41E35` light) to the search caret and destructive or error states.

Two macOS rendering details shaped the implementation:

- **Continuous corner clipping:** `pkg/ui`'s Metal squircle shader uses a `p = 2.7` SDF, which does not match Apple's `kCACornerCurveContinuous` curve. On the live `NSPanel`, Sigil renders a full-bleed vertical gradient (`radius: 0`, `border_w: 0`) over `NSVisualEffectMaterialPopover` and delegates the `10pt` continuous clip and `1pt` alpha rim to `CAMetalLayer` and `root.layer`. Headless PNG captures keep Metal border and squircle clipping with opaque stops.
- **Linear-light alpha calibration:** `pkg/ui` blends translucent colors in linear light. Interactive row fills (`hover`, `selected`, `press`) and borders use calibrated opaque sRGB values so contrast stays consistent and verifiable with `ui.tokens.meets_aa`, while the top `1pt` specular highlight uses a linear-light calibrated alpha (`0.028` dark, `0.588` light).

## Zero-animation keyboard loop

Summoning Sigil, typing queries, moving selection, and launching entries happen dozens of times per day and run without transition animations (`Style.snap_children: true`). Expanding from the `46pt` compact search bar to the `432pt` result panel resizes both the `NSPanel` and `ui.Scene` synchronously in the same turn so the first rendered frame matches the new height without jitter.
