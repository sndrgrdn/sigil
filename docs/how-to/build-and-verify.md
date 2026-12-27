# Build, verify, and package Sigil

Run all commands below from the repository root (`/Users/sander/Developer/sigil`).

## Run static checks, tests, and linting

Run the core verification gate:

```sh
just verify
```

This command runs three checks in sequence:

1. `blood check` verifies types, capabilities, and ownership across all four workspace packages.
2. `blood test` runs all 47 unit, property, model-checking (`pkg/verify`), SQLite, and headless Metal UI tests.
3. `blood lint pkg/sigil apps/` checks lexicon and style rules configured in `blood-lint.json`.

To check for dead code reachable from `sigil.main`:

```sh
blood lint --dead --entry sigil.main pkg/sigil apps/
```

## Run C and Objective-C sanitizers and runtime gates

Test the ARC C23 macOS bridge (`pkg/sigil/macos/native/*.m`) under AddressSanitizer and UndefinedBehaviorSanitizer:

```sh
just asan-macos
just ubsan-macos
```

Run strict lock-order, heap-scrub, and underflow guard checks:

```sh
just lockdep-test
just scrub-test
just guard-test
```

Verify that the release binary links only Apple system libraries (`/System/Library/` and `/usr/lib/`):

```sh
just otool-check
```

## Build and install the signed app bundle

Build a thin-LTO Apple Silicon release binary and ad-hoc signed bundle at `build/Sigil.app`:

```sh
just bundle
```

Build with profile-guided optimization (`--pgo`), which runs headless workloads across the compact bar, search results, calculator, actions, emoji picker, calculator history, and open benchmark before linking the final binary:

```sh
just bundle-pgo
```

Install the PGO-optimized bundle atomically into `/Applications/Sigil.app`:

```sh
just install
```

To sign with a Developer ID certificate instead of an ad-hoc signature, set `SIGN_IDENTITY`:

```sh
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" just bundle-pgo
```

## Capture headless previews and verify golden screenshots

Sigil supports headless Retina 2x Metal rendering without opening a visible window. Render previews into `build/preview/`:

```sh
mkdir -p build/preview
./build/Sigil.app/Contents/MacOS/Sigil --seed-demo --screenshot build/preview/root.png
./build/Sigil.app/Contents/MacOS/Sigil --seed-demo --light --screenshot build/preview/root-light.png
./build/Sigil.app/Contents/MacOS/Sigil --seed-demo --query "s" --screenshot build/preview/results.png
./build/Sigil.app/Contents/MacOS/Sigil --seed-demo --light --query "s" --screenshot build/preview/results-light.png
./build/Sigil.app/Contents/MacOS/Sigil --seed-demo --query "100 km in mi" --screenshot build/preview/calc.png
./build/Sigil.app/Contents/MacOS/Sigil --seed-demo --query "s" --actions --screenshot build/preview/actions.png
./build/Sigil.app/Contents/MacOS/Sigil --seed-demo --emoji-picker --screenshot build/preview/emoji.png
```

Compare current headless renders against committed golden baselines (`tests/goldens/emoji.png` and `tests/goldens/results.png`):

```sh
just golden-check
```

After intentional visual changes, inspect the rendered previews first and then refresh the baselines:

```sh
just golden-update
just golden-check
```

## Run benchmarks and release gates

Run the search and calculator benchmarks:

```sh
just bench
```

Measure headless open-frame median and p95 render times:

```sh
./build/Sigil.app/Contents/MacOS/Sigil --bench-open
```

Run the full release gate (`verify`, sanitizers, `lockdep-test`, `guard-test`, `bench`, `bundle-pgo`, and `golden-check`):

```sh
just release-gates
```
