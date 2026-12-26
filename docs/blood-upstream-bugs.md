# Blood Upstream Bug Log

Verified bugs, sharp regressions, and confirmed doc-vs-implementation defects encountered while building Sigil, collected for upstream reporting to `https://github.com/anomalyco/blood`.

- **Toolchain:** `blood 0.0.23 (#d1b78d0b, store vintage #ce5d0f30)`
- **Host:** `macOS arm64`

Log only verified Blood compiler, `std`, first-party `pkg/*`, linter, or doc-vs-implementation defects (never Sigil user mistakes).

## Entry template

```markdown
### BUG-XXX: Short title

- **Phase:** Phase N
- **Area:** compiler | std | pkg/ui | pkg/bsqlite | pkg/fuzzy | lint | docs
- **Severity:** blocker | bug | ergonomics | docs-mismatch
- **Summary:** One or two sentences describing what went wrong.
- **Minimal repro / exact diagnostic:**
  ```text
  command, minimal snippet, or verbatim error output
  ```
- **Workaround in Sigil:** What we did instead (or `None`).
- **Status:** Open
```

## Logged issues

### BUG-001: `blood_mac_register_material` has no Blood wrapper and is dead-stripped under `--release --lto=thin`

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
- **Workaround in Sigil:** Provide a `__attribute__((weak))` default stub for `blood_mac_register_material` returning `0u` in `pkg/sigil/macos/native/sigil_glass.m` and call it directly. In app builds, `pkg/ui`'s strong definition overrides the stub and is retained under `--release --lto=thin`; in `sigil.macos` tests without `pkg/ui`, the weak stub links cleanly.
- **Status:** Open

### BUG-002: `FloatingPanel` leaves opaque square `content_bg` visible when `glass_opacity` and `frost_opacity` are `0.0`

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
- **Workaround in Sigil:** Pass `frost_opacity: 0.003` in `Theme.glass_knobs` (`apps/sigil/theme.blood`) so `apply_glass` hides `content_bg`, clips `contentView.layer` to `PANEL_RADIUS` continuous squircle corners, and invalidates the shadow while keeping the behind-window frost invisible under the opaque Metal panel.
- **Status:** Open
