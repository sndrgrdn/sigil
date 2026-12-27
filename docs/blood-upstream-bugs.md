# Anomaly Upstream Bug Log (Blood, Bloodshot, Baku)

Verified bugs, sharp regressions, and confirmed doc-vs-implementation defects encountered while building and packaging Sigil, collected for upstream reporting to `anomalyco/blood`, `anomalyco/bloodshot`, and `anomalyco/baku`.

- **Blood:** `blood 0.0.23 (#d1b78d0b, store vintage #ce5d0f30)`
- **Bloodshot:** `bloodshot 0.1.1` (standalone CLI + `anomalyco/bloodshot` checkout)
- **Baku:** `ba 0.7.5 (9664773 2026-12-18)`
- **Host:** `macOS arm64`, `ffmpeg 9.0.2`

Log only verified upstream compiler, `std`, first-party `pkg/*`, CLI, linter, or doc-vs-implementation defects (never Sigil user mistakes).

## Entry template

```markdown
### BUG-XXX: Short title

- **Repo:** anomalyco/blood | anomalyco/bloodshot | anomalyco/baku
- **Area:** compiler | std | pkg/ui | pkg/bsqlite | cli | sheet | qa | lint | docs
- **Severity:** blocker | bug | ergonomics | docs-mismatch
- **Summary:** One or two sentences describing what went wrong.
- **Minimal repro / exact diagnostic:**
  ```text
  command, minimal snippet, or verbatim error output
  ```
- **Workaround in Sigil:** What we did instead (or `None`).
- **Status:** Open
```

## Blood (`anomalyco/blood`)

### BUG-001: `blood_mac_register_material` has no Blood wrapper and is dead-stripped under `--release --lto=thin`

- **Repo:** anomalyco/blood
- **Phase:** Phase 7
- **Area:** pkg/ui
- **Severity:** ergonomics
- **Summary:** `pkg/ui/mac/ui_abi.h` and `shell_mac.m` expose `blood_mac_register_material`, but `pkg/ui` has no Blood `Window.register_material` wrapper. Calling it via `dlsym(RTLD_DEFAULT, "blood_mac_register_material")` works in `--dev` builds, yet fails silently in `--release --lto=thin` because the symbol is dead-stripped.
- **Minimal repro / exact diagnostic:**
  ```text
  blood build sigil.main --release --lto=thin -o build/sigil-release
  nm build/sigil-release | grep register_material
  (missing in release; present as T _blood_mac_register_material in --dev)
  ```
- **Workaround in Sigil:** Provide a `__attribute__((weak))` default stub for `blood_mac_register_material` returning `0u` and call it directly when custom materials are needed. (Later removed when switching Sigil to Gary Carbon Glass `QUAD_GRADIENT`.)
- **Status:** Open

### BUG-002: `FloatingPanel` leaves opaque square `content_bg` visible when `glass_opacity` and `frost_opacity` are `0.0`

- **Repo:** anomalyco/blood
- **Phase:** Visual polish
- **Area:** pkg/ui
- **Severity:** bug
- **Summary:** In `pkg/ui` `mac/shell_mac.m`, `blood_ui_open` creates an opaque unrounded `NSView` (`s->content_bg`) behind `FloatingPanel` windows (`!s->is_overlay`), while `contentView.layer` starts with `cornerRadius = 0` and `masksToBounds = NO`. `apply_glass` returns early at line 830 when `glass_opacity <= 0.002` and `frost_opacity <= 0.002`, skipping `root.layer.cornerRadius`, `kCACornerCurveContinuous`, `masksToBounds = YES`, `s->content_bg.hidden = YES`, and `[s->window invalidateShadow]`.
- **Minimal repro / exact diagnostic:**
  ```text
  Open a ui.SurfaceMode.FloatingPanel window, render a rounded opaque panel with
  radius 12.0, and call sh.set_glass(GlassKnobs { glass_opacity: 0.0, frost_opacity: 0.0,
  tint_alpha: 0.0, corner_radius: 12.0, .. }). Square opaque corners show behind the
  rounded Metal border.
  ```
- **Workaround in Sigil:** Keep `frost_opacity: 0.003` when `reduce_transparency` is enabled in `Theme.glass_knobs` (`apps/sigil/theme.blood`) so `apply_glass` hides `content_bg`, clips `contentView.layer` to `PANEL_RADIUS` continuous corners, and invalidates the window shadow.
- **Status:** Open

## Bloodshot (`anomalyco/bloodshot`)

### BS-001: Standalone `bloodshot 0.1.1` CLI cannot run `project still` or `project render` outside a Bloodshot checkout

- **Repo:** anomalyco/bloodshot
- **Area:** cli (`project`)
- **Severity:** bug
- **Upstream:** `https://github.com/anomalyco/bloodshot/issues/76` (open; already tracked including `project still` and `project render`)
- **Summary:** The standalone binary installed by `https://anoma.ly/release/bloodshot/cli/stable/install` (`bloodshot 0.1.1`) runs `bloodshot project validate`, `schema`, and `probe`, but `bloodshot project still` and `bloodshot project render` fail because they try to execute `<cwd>/scripts/bloodshot`. Overriding `BLOODSHOT_WRAPPER="$(which bloodshot)"` fails because the standalone binary does not recognize `_project-render`.
- **Minimal repro / exact diagnostic:**
  ```text
  bloodshot project still marketing/icon.json --transparent --at 0 -o docs/assets/icon.png
  {"ok":false,"code":"failed","message":"cannot run /Users/sander/Developer/sigil/scripts/bloodshot"}

  BLOODSHOT_WRAPPER="$(which bloodshot)" bloodshot project still marketing/icon.json --transparent --at 0 -o docs/assets/icon.png
  {"ok":false,"code":"metal_render","field":"render","message":"bloodshot: unknown command '_project-render'\nRun 'bloodshot --help' for usage."}
  ```
- **Workaround in Sigil:** Clone `anomalyco/bloodshot` into `~/.cache/checkouts/github.com/anomalyco/bloodshot`, run `./scripts/bloodshot setup`, and invoke `./scripts/bloodshot project still|render` from that checkout.
- **Status:** Tracked upstream (#76)

### BS-002: `bloodshot sheet --in <video.mp4>` passes removed `-vsync` flag to `ffmpeg 9.0.2`

- **Repo:** anomalyco/bloodshot
- **Area:** sheet
- **Severity:** bug
- **Upstream:** `https://github.com/anomalyco/bloodshot/issues/51` (fixed on `main` after `0.1.1`)
- **Summary:** Passing an `.mp4` video to `bloodshot sheet --in` in `0.1.1` invokes `ffmpeg` with the removed `-vsync` CLI option instead of `-fps_mode`, failing immediately on Homebrew `ffmpeg 9.0.2`.
- **Minimal repro / exact diagnostic:**
  ```text
  bloodshot sheet --in marketing/sigil-promo.mp4 --frames 20,60,150 --cols 3 --tile-w 640 --labels --out build/marketing/promo-sheet.png
  sheet: ffmpeg failed extracting '/Users/sander/Developer/sigil/marketing/sigil-promo.mp4': Unrecognized option 'vsync'.
  Error splitting the argument list: Option not found
  ```
- **Workaround in Sigil:** Render key frames via `project still --at <frame>` and pass comma-separated PNG paths to `bloodshot sheet --in f18.png,f65.png,...`.
- **Status:** Fixed on `main` (#51)

### BS-003: 33 of 35 `bloodshot project <verb> --help` subcommands still fail after #79

- **Repo:** anomalyco/bloodshot
- **Area:** cli (`project`)
- **Severity:** bug
- **Upstream:** `https://github.com/anomalyco/bloodshot/issues/143`
- **Summary:** After #79 added `--help` for `project validate`, only `validate` and `preview` exit 0 on `main` (`a2abdbf479cffd4a6163338211357da1a411628d`). The remaining 33 of 35 `project` verbs (including `still`, `render`, `fonts`, `probe`, `init`, `schema`, `apply`, `diff`, `inspect`, `sample`, `scopes`, and `captions`) exit 2 with `not_implemented` or `usage` errors.
- **Minimal repro / exact diagnostic:**
  ```text
  bloodshot project still --help
  {"ok":false,"code":"not_implemented","field":"command","message":"flag --help is not yet implemented in Blood"}

  bloodshot project fonts --help
  {"ok":false,"code":"not_implemented","field":"command","message":"flag --help is not yet implemented in Blood"}
  ```
- **Workaround in Sigil:** Read `bloodshot project schema --section generators --pretty` and pass `.ttf` font paths relative to the JSON project directly.
- **Status:** Reported (#143)

## Baku (`anomalyco/baku`)

No bugs encountered while building and rendering the 3D Sigil emblem (`ba 0.7.5`, Blender 5.3 Cycles GPU on Apple Silicon Metal, `bulk.mesh_upload`, `render.contact_sheet`, `render.frame`, `session.shutdown`).
