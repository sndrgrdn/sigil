# Blood 0.0.23 Engineering Playbook for Sigil

Source-verified reference audited from `/Users/sander/.cache/checkouts/github.com/anomalyco/blood` (`docs/`, `compiler/`, `std/`, `pkg/`). Every symbol, signature, constant, and trap listed here was checked directly in source before Phase 1 implementation.

## 1. Language and Type-System Superpowers

### Refinement types, contracts, and the BIR prover

- Refinement types: `type Percent = u64 where self <= 100`. `Percent(n)` traps on violation; `Percent.check(n)` returns `Option<Percent>`. Unsigned literals and path-guarded values (`if n <= 100 { ... }`) are proved statically.
- Contracts (`requires` / `ensures`): valid on free `fn`s only (not trait/impl, service/layer, or `@intrinsic`). Clauses must be pure, total `bool` expressions.
- `compiler/prove` is a certificate-checking abstract interpreter (no SMT, no `assume`, no `--no-prove` flag) that discharges bounds, overflow, negation, div-by-zero, and shift guards before LLVM.
- Prover-friendly patterns:
  1. Pass `(bytes, at, end)` with `at <= end && end <= bytes.len()`, not remaining length `rem <= len - at`.
  2. Write `at <= len` before `len - at` in `requires` (short-circuiting `&&` proves no underflow).
  3. Bound loops with `while len - at >= K` after proving `at <= len`.
  4. Use `<`, `<=`, `>`, `>=` rather than `!=` (`uspan_cmp_bound` ignores `CmpOp.Ne`).
- `CAP_LIMIT` (`1 << 48`) niche: 64-bit `buf<T>` reserves `>= 2^48` in `cap` for enum niches, so `vb_len_of` automatically proves lengths lie in `[0, 2^48 - 1]`.

### Zero-RC ownership, `from {}` views, and `linear` types

- 64-bit `buf<T>` is 24 bytes `{ ptr, len, cap }`; `str` is 24 bytes with `<= 23` bytes inline SSO; `Box<T>` is 8 bytes; recursive enum cells are headerless and uniquely owned. Values drop at last use, not block end.
- **FFI trap:** C holding a pointer into a Blood buffer is not a Blood use. Pin live buffers with `defer keep(v)` where `priv fn keep<T>(_v: T) {}`.
- Field-sensitive and effect-sensitive borrows allow mutating `g.score` while holding a view of `g.name`, temporarily leaving a `mut` place empty between statements, and Polonius-style branch-early returns.
- `let r = rows[i]` copies out a view value; write `rows[i].n = 5` to mutate in place.
- `from { ... }` annotates view origin ceilings. `from {}` proves a function returns owned or static data borrowing nothing. Note that `-> str` returning `s[a..b]` still loans `s` unless cloned or owned.
- `linear struct` / `linear enum` types must be consumed exactly once and are sealed to their exact `(package, namespace, realm)` home.
- `?Discard`: `fn`/`impl`/`trait` plain `<T>` implies `Discard`; write `<T: ?Discard>` to accept linear values. Struct and enum headers have no implicit `Discard` (`Option<Fd>` works directly). Error types in `fails { E }` must satisfy `Discard`.
- Matching owned linear `Option`: write `if move x is .Some(v)` or `let .Some(v) = x else { return }` (nested `Option<Option<Fd>>` needs `match move x`).
- Linear Vec helpers: `Vec.new_linear<T>()`, `push_linear`, `pop_linear`, `Vec.drain_with(move v) { move x => ... }`.

### Services, layers, bundles, and `shareable service`

- `service S default S.Live { ... }` auto-wires stateless, non-failing, param-free defaults in `main` only (tests must always `provide` explicitly).
- `provide { S.Live, S.Auth, S.Log }` sorts distinct services topologically, drops stateful layers LIFO, and stacks wrapping layers left-to-right.
- Forwarding layers use `..` to delegate omitted non-`priv` ops to the outer service.
- Stateful layers (`layer S.Impl(params): S fails { E }`) accept `view` or `move` params only (never `mut`). Each `let`, `defer`, and `errdefer` step must be one direct non-generic call.
- `bundle B = { A, C }` expands recursively in both `provide` and `needs`. `provide { std.sys.Host }` charges `caps` lazily per member called.
- `shareable service` promises all Blood layers hold only `Shareable + Portable` state and `needs` only forwardable services, enabling `fork`, `par_map`, and `par_for_chunks_mut`. `shareable extern service` marks C symbols MT-safe.

### Built-in `@derive` inventory for Sigil

Never derive or `impl` `std.Clone`, `std.Copy`, `std.Discard`, `std.Storable`, `std.Portable`, or `std.Shareable` (all structurally decided).

| Derive | Superpower for Sigil |
| --- | --- |
| `Copy` | Zero-cost value copies (keep `<= 64` bytes). |
| `Eq`, `Ord`, `Hash`, `Show`, `Default` | Standard structural traits (`Eq`/`Ord` compare enum tags first). |
| `std.Json` | `@std.Json(omit_empty, rename, alias, rename_all, default, flatten, raw, transparent, tag, deny_unknown_fields)` plus zero-copy `std.json.Cursor`. |
| `std.SoA` | Emits `{T}.SoA` (sealed `Vec<F>` columns), `{T}.SoA.View` (`[F]` slices), `{T}.SoA.Ref` (zero-copy `view F` row), `{T}.SoA.Iter` (use `while it.next() is .Some(row)`), forwards `Eq`/`Show`/`Json`. Ideal for hot catalog scoring columns. |
| `std.Enum` | Bundle expanding to `[std.Name, std.FromName, std.Variants, std.arena.Ordinal]`. |
| `std.BitFlags` | `1u64 << ordinal` flag sets. |
| `std.Draw` | Tape-backed random generation and ShortLex shrinking for `pkg/verify`. |
| `bind.Pack` | Canonical binary codec (rejects non-canonical varints; ZigZag signed ints). |
| `cli.Command`, `cli.Value` | Full CLI parsing including directly on functions (`Command_for_<fn>`). |
| `abi.C`, `abi.Metal`, `abi.Wgsl`, `abi.Hlsl`, `abi.Swift` | Layout-verified C11, Metal, WGSL, HLSL, and Swift declarations directly from Blood structs/enums. |
| `verify.Statechart` | Emits Mermaid `stateDiagram-v2` diagrams with unreachable node overlays from `Proved` spaces. |

### Secret weapons in the language and stdlib

- **`@interpolator` tagged strings:** Mark `Tag.begin(holes, static_bytes) -> Builder` with `@interpolator` for injection-proof SQL (`sql"..."`), shell, or URL builders with zero-alloc SSO fast paths.
- **Comptime budgets:** Default `50,000,000` steps / `1,000,000` allocs / `64 MiB` VM bytes; override via `@budget` up to `500,000,000` steps / `10,000,000` allocs. In `v0.0.23`, staged comptime runs on the BIR VM only (the native LLVM comptime worker and `BLOOD_COMPTIME_{NATIVE,DIFF,OPT}` were removed).
- **Storable function values:** `T -> R` closure parameters are second-class and cannot be stored or returned; declare `fn(T) -> R` when storing or returning pure functions or non-capturing closures (no `needs` or `fails`).
- **Offline signature indexes:** The `blood` skill ships `std.sig` and `pkg.sig` alongside `blood map --sig` and `blood show --docs`.
- **Uncaught `main` error formatting:** In `v0.0.23`+, uncaught errors exiting `main` print only the error type name (no payload fields). Catch and format structured errors explicitly at app/CLI roots.
- **Prefer `[T]` / `[T; N]` for `const` tables** (not `Vec<T>`). Small pure baked constants mirror `available_externally` across shards.
- **`std.mem`:** `take`, `replace`, `swap`, `size_of`, `align_of`, `same_type`, `volatile_zero`, `volatile_zero_slice`, and **`std.mem.trim_heap()`** (calls `malloc_zone_pressure_relief` on macOS when hiding Sigil to keep resident memory minimal).
- **`std.mem.Arena`:** Scoped bump arena (`provide { std.mem.Arena } { ... }`); arena allocations do not count against `@budget(max_heap_allocs)`.
- **List comprehensions:** `[entry.name.clone() for entry in entries if entry.ok]`.
- **Implicit unsigned widening & non-trapping ops:** Comparisons and unsigned shifts implicitly zero-extend narrower unsigned operands. `rotate_left`/`rotate_right`, `reverse_bits`, and `swap_bytes` (unsigned) never trap. Float-to-int `to_*()` saturates and maps `NaN` to `0`.
- **Built-in refactoring tool:** `blood rewrite --pass NAME` (5 safe idempotent passes: `namespace-semicolon`, `explicit-visibility`, `bare-match-variant`, `callable-type`, `attribute-syntax`; never run reserved `flip-visibility`), `blood map --hotspots`, `blood map --smells`, and `blood show --expanded SYM`.
- **FFI `v0.0.23` safety rules:** Passing `NULL` for a non-`Option` `CStr`, `std.ffi.Ptr`, `std.ffi.MutPtr`, or struct traps on entry; relative linker rpaths and Linux `$ORIGIN` are refused; use `--rt-prefix NAME` when linking multiple static libraries together; `AlwaysShared` for `objc.SendableRetained` was removed.

## 2. `pkg/ui` (Metal) and Graphics Stack for Sigil

### Windowing and floating panel (`Window.open`, no `Window.open_with`)

`Window.open_with` does not exist in Blood `0.0.23`. Call `Window.open(w, h, title, theme, mode)` directly with `ui.SurfaceMode.FloatingPanel`:

- `start_hidden: true` keeps the window warm and invisible until summoned.
- `focus: ui.PanelFocus.Activating` (or `NonActivating`, `NoKey`).
- `FloatingPanel` sets `floatingPanel = YES`, `NSFloatingWindowLevel`, `hidesOnDeactivate = NO`, `CanJoinAllSpaces | FullScreenAuxiliary | Stationary`, `opaque = NO`, `clearColor`, `acceptsMouseMovedEvents = YES`, and a 120 Hz `CADisplayLink` (`CAFrameRateRangeMake(80, 120, 120)`).
- **Critical trap:** Even for `FloatingPanel`, `shell_mac.m` creates an opaque `content_bg` `NSView` behind Metal. It is only hidden after `Window.set_glass` is called with `glass_opacity > 0.002` or `frost_opacity > 0.002`.
- **Thread trap:** Closing a windowed surface off the macOS main thread returns `ui.engine.CLOSE_WRONG_THREAD` (`1`) without closing.

### Built-in launcher superpowers on `ui.Window`

- **`Window.register_hotkey(mut sh, id: u32, key_code: u32, mods: ui.Mods) -> bool`** (`CAP_HOTKEYS`): Uses Carbon `RegisterEventHotKey` and delivers `EV_HOTKEY (11)` -> `ui.KeyIn.Hotkey { id }`. `key_code` is a macOS virtual key code (`49` = Space), not ASCII. **No `CGEventTap` or Accessibility permission is required just to summon Sigil.**
- **`Window.set_visible(mut sh, visible: bool)`**: `false` clears pointer latch, pauses `CADisplayLink`, and calls `orderOut:nil`; `true` brings front, makes key, and focuses `metal_view`.
- **`Window.set_dock_icon_visible(mut sh, visible: bool)`** (`CAP_DOCK_ICON`): Switches `Regular` vs `Accessory` activation policy.
- **`Window.hide_to_app(mut sh, target_pid: i32) -> bool`** (`CAP_HIDE_TO_APP`): Orders out, pauses display link, calls `[NSApp yieldActivationToApplication:target]` (macOS 14+) + `[target activateWithOptions:0]`; if `target_pid <= 0`, calls `[NSApp hide:nil]`.
- **Critical trap on `Window.launch_prev_pid(sh)`:** Captured only once at process startup. For a persistent launcher woken repeatedly by hotkey, capture `NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier` in `sigil.macos` right before showing and pass that PID to `hide_to_app`.
- **`Window.panel_has_key_focus(sh)`** (`CAP_PANEL_ORIGIN`): Check on `EV_BLUR` to auto-dismiss on click outside. Returns `true` when hidden, headless, non-panel, or mid-policy change.
- **`Window.display_at_pointer(sh)` / `Window.window_display(sh)` / `Window.set_panel_origin(mut sh, x, y)`**: **Coordinate trap:** macOS uses bottom-left Cocoa screen coordinates (not top-left). `set_panel_origin` rejects rects that do not intersect any screen's `visibleFrame` by at least `min(w, 32) x min(h, 24)` pt.
- **`Window.set_logical_size(mut sh, w_pt, h_pt)`**: Programmatic resize suppresses `EV_RESIZE`; update `Scene` viewport and re-apply `panel_origin` if height changes.
- **`Window.set_glass(mut sh, knobs: ui.GlassKnobs)`** (`CAP_GLASS`): Uses macOS 26+ `NSGlassEffectView` (falling back to `NSVisualEffectView` on older macOS) with `kCACornerCurveContinuous`. **Trap:** `Window.set_theme` overwrites `glass.appearance`, so re-apply `set_glass` after theme polarity flips.
- **`Window.haptic(sh, kind)`** (`CAP_HAPTICS`): `HAPTIC_ALIGNMENT (0)`, `HAPTIC_LEVEL_CHANGE (1)`, `HAPTIC_GENERIC (2)`.
- **`Window.watch_fd(sh, fd, event_kind)`**: One-shot GCD read source (cap 256). Must call `FdWake.rearm()` after draining and `FdWake.close()` explicitly (`Window.close` does not cancel FD watches).
- **`Window.post_event(sh, kind, mods, a, b)`** (`blood_ui_post_event`): Thread-safe enqueue + wake for worker threads (coords packed in 1/16 pt).
- **C-only escape hatches:** `blood_mac_nswindow(uint64_t host)` (returns autoreleased `NSWindow*`) and `blood_mac_register_material(host, slot, msl_src, msl_len, fn_name, fn_len)` (registers up to 8 custom Metal fragment shaders selected by `QuadInst.kind = 64 + slot`; auto-prepends `ui_shaders_msl` if `"struct QuadInst"` is absent; must match dual-source `QuadFOut` contract).

### Rendering, zero-alloc 120 Hz, color, and frost traps

- **`QuadInst`** (80B `@repr(C, nopad)`): `QUAD_RECT (0)`, `QUAD_VIBRANCY (1)`, `QUAD_GLASS (2)`, `QUAD_GLASS_PILL (3)`, `QUAD_GLOW (4)`, `QUAD_GRADIENT (5)`, custom materials `64 + slot` (`1..=8`).
- **`View.live_box(slot)` + `FrameBuffers.apply_live(values)`**: Updates fills and local rects at 120 Hz with zero rebuild/layout/encode. **Trap:** incompatible with `vibrancy`, `gradient`, `glass != .Flat`, or `frost != 0.0` on any bound node.
- **`Style.frost` (`QUAD_FROST`) vs `Window.set_glass` vs `Style.glass`:**
  - `Window.set_glass`: behind-window desktop glass.
  - `Style.frost`: in-window blur of base layer under overlay. Silently zeroed unless `Style.overlay: true`; capped at 8 frosted quads; flips `CAMetalLayer.framebufferOnly = NO`; overwrites `border.w` (disabling `GlassRim.prism`).
  - `Style.glass` (`QUAD_GLASS`): repurposes `QuadInst.shadow` for `(sheen, corner, wash, 0)`, so `Style.shadow_*` is ignored.
- **Color blending trap:** `ui.Color` stores linear RGBA and Metal blends in linear light (`MTLPixelFormatBGRA8Unorm_sRGB`). Pre-composite solid UI surface steps using `ui.Color.over_srgb` / `mix_srgb`. Note `TextRun.rgba` and `IconRun.rgba` are sRGB `[u8; 4]`.
- **Typography:** `FACE_REGULAR (0)`, `FACE_MEDIUM (1)`, `FACE_SEMIBOLD (2)`, `FACE_BOLD (3)`, `FACE_MONO (4)`, `FACE_LIGHT (5)`, **`FACE_TABULAR_MONO (6)`**, `FACE_USER (16..255)` via `Window.font` / `Window.font_features`. `Style.text_trim: .Cap` centers text optically inside rows and pills.
- **`TextOverflow.FadeEnd` trap:** Exists on `ui.tokens.layout_rich`, not on `ui.Style` or `View.text`. Use `QUAD_GRADIENT` right-edge fade masks or `layout_rich` / `measure_text` + `ui.snap_utf8_cluster`.

### Icons, virtualized lists, input, widgets, and motion

- **Native icon atlas (no `load_icon` function):** `View.icon(key, symbol_or_path, size, spec)` and `View.system_symbol(...)` with `IconKind.{Symbol, File, Emoji, Prewarm}` and `IconTint.Native` rasterize lazily into a 2048x2048 Metal atlas with async repaint. `.File` pulls macOS `.app` bundle icons via `NSWorkspace` with zero custom Objective-C icon code.
- **Custom bitmaps:** `pkg/image` decode -> `Window.upload_image` / `replace_image` / `release_image` -> `View.image`.
- **Virtualized lists:** `ui.VList` + `View.list` (Fenwick tree supporting sticky section headers via `heads[i] = true`). `heights` and `scroll_to` use `1/64` pt (`ui.engine.units(pt)`); `view`/`over`/`scroll_by` use `f32` points. **Trap:** `v.list` ignores `Box.gap` (pad inside rows) and sets `reads_viewport = true`.
- **Text fields & IME:** `View.field` (engine-managed caret/undo) or `View.text_field` + `ui.TextField` (caller-owned). `CAP_IME` preedit/commit and `Cmd+C/X/V` sync automatically through `step_host_with`. Focus via `cmds.focus(ui.key("search"))`.
- **Key precedence:** `View.on_key` (focused) > `View.on_input` (focused) > `View.key` (topmost overlay wins) > built-in editing. Attach `Down`/`Up`/`Enter`/`Escape` with `v.on_key` on the search field.
- **`ui.kit` widgets:** `badge`, `kbd`, `button`, `icon_button`, `popover`, `menu_with` (`MenuState` with keyboard navigation and typeahead, ideal for `Ctrl+K` Action Panel), `dialog`, `drawer`, `select`, `tabs`, `segments`, `switch`, `checkbox`, `slider`, `progress`, `spinner`, `skeleton`, `toast_stack`, `tooltip_with`, `callout`, `empty_state`, `divider_oriented`, `card_toned`, `avatar_*`, `rolling_number`. Note argument order varies across widgets (`switch` puts `msg` before `theme`; `button`/`menu` put `theme` before `msg`).
- **Motion:** `ui.motion.{INSTANT, SNAP, SETTLE, REFLOW, GLIDE, MORPH, POP, DRIFT, SWIFT, LEAD, TRAIL, CAMERA}`. `View.spring`, `View.spring_size`, `Style.animate`, `Style.transition` (`.Inherit` does not animate; opt in explicitly), `Style.fade_enter`/`fade_exit`, `Style.snap_children: true` (essential for filtered result lists), `View.slide_text`, `View.shared(tag)`, `Scene.prefer(.Full|.Reduced|.Instant)`.
- **Sibling pure-Blood graphics packages (`caps: []`):** `pkg/motion`, `pkg/color` (Oklab, OKLCH, Display P3, zero-alloc `parse_{hex,rgb,oklch}`), `pkg/shader` (12 procedural WGSL/MSL shaders; note `Shader.msl()` uses fullscreen-triangle buffer bindings, different from `blood_mac_register_material`), `pkg/materials` (20 OpenPBR recipes), `pkg/image` (PNG/JPEG/GIF/WebP/BMP/QOI, Lanczos3, `LodCache`, `diff`).

### Direct `ui.Window` + `ui.Scene` loop traps

1. Always use **`Scene.step_host_with(state, mut sh, draw)`** in production (real CoreText metrics), never `step_with(..., OutlineText {})` (headless tests only).
2. When `scene.wants_frame()` flips `true -> false`, flush one final `.Idle` frame with `active = false` so `shell_mac.m` pauses `CADisplayLink`.
3. Do not use `ui.app.Runner` for Sigil because its internal visibility state machine (`host_vis`, `pending_reveal`, `hidden_by_user`) fights `EV_HOTKEY`, `EV_BLUR`, and `hide_to_app`.

### Visual QA and headless testing

- `ui.Window.headless(.Dark)` / `headless_with`, `ui.FakeShell`, `ui.OutlineText`, `ui.Tape`.
- `ui.audit_frame_panes` detects `ClipViolation`, `UnscrolledTopFade`/`BottomFade`, `ZeroSizeDraw`, `TextOverflow`, `OffscreenSelection`, `SiblingOverlap`, `NonFiniteDraw`, `DuplicateRef` (zero alloc on clean frames).
- `ui.lint_layout` and `ui.lint_contrast` / `lint_contrast_pixels`.
- `Window.present_offscreen` + `Window.screenshot` / `read_pixels` + `pkg/image.diff` (`DiffOptions.within(1)`) for deterministic PNG golden tests.

## 3. First-Party Packages and `std` Power Map

| Package / Module | `caps` | How Sigil uses it | Verified traps and limits |
| --- | --- | --- | --- |
| `pkg/fuzzy` | `[]` | Zero-alloc warm `Matcher` (`score_only_folded`, `match_indices_folded_into`), SIMD prefilter + Gotoh Smith-Waterman DP (`MAX_DP_NEEDLE = 256`, `MAX_DP_HAYSTACK = 4096`), camel/delim bonuses | No typo tolerance and single-channel only. Wrap inside Sigil's clean-room Raycast multi-channel ranker + 1-edit Damerau-Levenshtein fallback. |
| `pkg/bsqlite` | `[.Clock, .Fs, .Stdio]` | `Database.open_rw_trusted_with_key(path, std.crypto.SipKey.random())`, WAL + `PRAGMA fullfsync=ON`, `transaction_immediate`, `exec_params`/`query_params`/`returning_params`, `OwnedVal`, FTS5 (`porter`/`unicode61`) | **SQL clock is stopped at `2026-12-15 16:00:00 UTC`** until `db.set_clock_wall_ns(...)` is called. FTS5 `prefix=` and `NOT MATCH` unsupported. Default non-`_with_key` uses zero `SipKey`. |
| `pkg/walk` | `[.Env, .Fs]` | `RawWalk` calls macOS `getattrlistbulk(2)` for 1-syscall metadata on `/Applications` and `script-commands` (`no_ignore: true`, `max_depth: 2`) | `RawWalk.next` needs `std.os.Libc` + `walk.DarwinBulkSys`. High-level `Walk.next` needs `Fs` only. |
| `pkg/watch` | `[.Clock, .Env, .Fs]` | Zero-C macOS `FSEvents` (`dlopen`/`dlsym`), handles atomic rename (`Renamed \| Modified` -> `Update`) | Reserves ~4.13 MiB pinned ring per root. Watch parent dirs (never files). `pump`/`next_batch` need `Libc`. No exposed poll fd (run on worker + `Channel` + `Window.post_event`). Drain `take_overflow`. |
| `pkg/decimal` | `[]` | 16B `Copy` 96-bit exact base-10 calculator arithmetic, 7 rounding modes, zero-alloc parse/format | No transcendentals; max scale 28; `from_f64` fails on `NaN`/`±Inf`. |
| `pkg/rational` | `[]` | Exact fractions spilling to `BigInt`, ideal for exact unit conversions (`inch = 254/10000 m`, `°F = 9/5 °C + 32`) | `parse` rejects whitespace and `0x`/`0b`/`0o`. |
| `std.f64` | `[]` | 1216-bit Payne-Hanek trig, `exp`, `ln`, `sqrt`, `cbrt`, `fma`, `erf`, `is_nan`, `is_finite` | **`pkg/math` is 3D graphics, not scalar calculator math.** `f64.clamp` traps on `NaN` bounds; `to_i64`/`to_u64` map `NaN` to `0`. |
| `std.time` / `pkg/time` | `[]` / `[.Fs]` | Checked date math (`add_days_checked`, `add_months_checked`) + RFC 8536/9636 TZif timezones (`"3pm Tokyo in NYC"`) | Unchecked `add_days`/`add_months` trap out of range; `pkg/time` rejects `right/*` leap-second TZif files. |
| `pkg/toml` | `[]` | Strict TOML 1.1/1.0 parser and **comment-preserving editor** (`pkg/toml/edit.blood`: `set_value`, `delete_path`, `edit`, `format`) | Max nesting 64. There is no separate `pkg/toml/edit` subpackage. |
| `pkg/color` | `[]` | Oklab, OKLCH, Display P3, zero-alloc `parse_hex`/`parse_rgb`/`parse_oklch` for clipboard color swatches | None. |
| `pkg/trie` | `[]` | `RadixMap<V>` / `RadixSet` (SIMD `Node16`, 32B nodes) for aliases, bang-prefixes, and snippet triggers | Mutable single-owner. |
| `pkg/cache` | `[]` | Weighted `TinyLfu` / `Lru` / `ShardedCache` (128B padded) + single-flight `Loading` | Unseeded `std.Hash`; values must be discardable. |
| `pkg/pool` | `[]` | Bounded LIFO pools with linear `LeaseTicket` supporting `?Discard` (warm `bsqlite` readers / `fuzzy.Matcher`) | None. |
| `pkg/image` | `[]` | Pure-Blood PNG/JPEG/GIF/WebP/BMP/QOI decode/encode, Lanczos3, `LodCache`, `diff` | None. |
| `pkg/regex` | `[]` | Linear-time DFA + PikeVM + Teddy prefilters | Default `ConstBounded` budget refuses complex patterns; pass `CompileOptions { budget: .Runtime }` for user patterns. |
| `pkg/log` | `[.Clock, .Env, .Fs, .Stdio]` | `Ring` (in-app debug view) + rotating JSONL `File` | Zero `.Net`. |
| `pkg/schedule` | `[.Clock]` | Retry backoff + `CronSchedule` DST-aware cron | Only `run.blood` runners need `Clock`. |

### Key `std` primitives for Sigil

- `std.simd`: `boolx{2..64}`, `i8x{16,32,64}`, `u8x{16,32,64}`, `i16x{8,16}`, `u16x16`, `i32x{4,8,16}`, `u32x{4,8}`, `f16x{2,4,8}`, `f32x{2,4,8}`, `f64x{2,4}` (no `u64x*`/`i64x*`/`u16x8`).
- `std.bytes`: `find_non_ascii`, `mask64`, `find_byte`, `eq_ignore_ascii_case`, `next_line`, `validate_utf8`, `Bytes.write_spare` (`SpareWriter`), `Bytes.into_str` (zero-copy validated UTF-8 transfer).
- Maps: `std.SecureMap` (SipHash-1-3, use for untrusted external keys like clipboard items and paths) vs `std.OrderedMap` (insertion-order SwissTable, trusted config/command keys only).
- Concurrency: `std.sync.CachePadded<T>` (128B Apple Silicon lines), linear `Channel<T>` / `Sink<T>` / `Receiver<T>`, `std.sys.Poll` (`kqueue`) + `Waker` + `TimerHeap` (`TIMER_TOKEN_TAG = 0xffff_fffe_0000_0000` reserved), `std.tasks` (`PoolTasks` live; note native `Tasks.Deterministic` runs `fork` inline so `with_timeout` preemption requires `--engine vm`).
- Atomic persistence: `std.sys.AtomicFile.commit_durable_staged` (splits `Sync|Close|Rename` from `SyncDir` via `e.is_published()`).
- Secrets/redaction: `std.crypto.Secret<T: Wipe>` (early pre-alpha/unaudited; `str` is not `Wipe`, use `Secret<Vec<u8>>`) and `std.Redacted<T>`.
- Hashing: `std.Hash` (64-bit FNV-1a), `std.hash.{Xxh64, WyHash, Blake3}` (`blood.Hash` is compiler-internal, not in `std`).

## 4. Compiler, Sharding, Profiling, Sanitizers, and Verification

### Multi-shard inlining cliff (exact `0.0.23` thresholds)

- A release build stays 1 LLVM module iff `units <= 256` and `total_wops <= 6,000`. Crossing either jumps to `k = 8` shards (then `16, 32, 64, 128`).
- Cross-shard `available_externally` leaf mirror caps without LTO:
  - Tier 0: `<= 14` wops (`<= 3` blocks, no calls/loops).
  - Fixed-array SROA leaf: `<= 128` wops (auto-`alwaysinline`).
  - Tier 1 (unmarked): `<= 40` wops.
  - Tier 2 (unmarked): `41..=96` wops (`>= 3` sites or loop site).
  - Unmarked `> 96` wops: never mirrored across shards without LTO or `@inline`.
  - Soft `@inline`: up to `256` wops (competes for shard budget).
  - `@inline(always)`: up to `2,048` wops, uncapped for direct callers.
- **`--lto thin`** uses a `Hub` shard class (`@inline(always)` + `<= 96` wops) and eliminates the multi-shard cliff while keeping incremental links fast. Use `--lto full` for final release builds/benchmarks.
- **`@budget(...)`** blocks inlining (emits frame); place only on private test wrappers, never hot production leaves.

### Release flags, `blood profile`, and `blood bench`

- `BLOOD_CPU=apple-m1` default (universal M1 through M4+); override with `native` for local tuning or `generic` for portability.
- Two-step PGO: `blood build ENTRY --pgo generate=/tmp/prof`, run workload, `llvm-profdata merge -o merged.profdata /tmp/prof/*.profraw`, inspect via `blood profile --profdata merged.profdata`, rebuild with `--pgo use=merged.profdata --lto thin`.
- `blood profile` flags: `--static` (traps, spills, leaf tiers), `--prove`, `--alloc`, `--heap-live`, `--fn SUBSTR --asm`, `--mca` (`llvm-mca` port pressure), `--diff-asm PATH[:SYM]`, `--folded PATH` (FlameGraph), `--samply`, `--against CMD` (paired A/B), `--save TAG` / `--compare TAG` (exits 2 on regression).
- `blood bench`: `pub fn bench_*(mut b: std.perf.Bencher) -> u64` (pure, no `needs`/`fails`/`requires`/generics) with `--hw` and `--compare REF`.

### Sanitizers and runtime detectors

- **`BLOOD_RT_LOCKDEP=strict`:** zero-cost-when-off lock-order inversion detector; traps `TRAP_DEADLOCK` on cycles or calling `Waker.wake`/`release` while holding a tracked mutex.
- **`BLOOD_RT_SCRUB=1`:** fills freed memory with `0xDD` and checks before reuse.
- **`BLOOD_RT_NOCACHE=1`:** disables per-thread free lists / 16 KiB slabs (also disables verdict caching).
- **`--guard` / `--guard=underflow`:** page-guarded heap vault with `PROT_NONE` pages and canaries.
- **Mutually exclusive `--asan`, `--tsan`, `--ubsan`** (all incompatible with `--guard`):
  - `--tsan` forces `BLOOD_RT_NOCACHE=1`, which bypasses `std/rt/slab.blood`'s 16 KiB slab Dekker remote-free protocol (for `blood build --tsan`, pass `BLOOD_RT_NOCACHE=1` manually at runtime).
  - `--ubsan` emits zero IR instrumentation on Blood code; it instruments linked C/Objective-C sources only (`-fsanitize=undefined -fno-sanitize-recover=undefined`).

### `pkg/verify` ladder and `TestTier` caching

- Full ladder: `verify.property` / `check`, `verify.compare` / `check_compare`, `verify.spec.explore` / `try_explore`, `sp.fold()` (`Symmetric<S>` up to `32,768` states), `sp.liveness` / `liveness_of` (64 distinct law bits), `sp.conform` / `refine` / `refine_out` (`Exact` only), `sp.linearizable` (Wing-Gong), `verify.simulate` / `campaign` / `sweep` with `ReachTracker` and `SwarmMask`, `verify.breaks` / `assert_all_break` mutation gates, and `@derive(verify.Statechart)`.
- **Verified `0.0.23` fact:** `explore_dpor` does not exist in `pkg/verify`. Use `verify.spec` models, `Tasks.Deterministic` on `--engine vm`, `BLOOD_RT_LOCKDEP=strict`, and `--tsan`.
- **Replay token trap:** `blood test --replay bt1_...` only works on top-level `test "..." (seed: u64)` roots; in-process `verify.*` drivers use `replay:` / `regress:` / `replay_simulate`.
- **Verdict caching (5 tiers):** `Pure`, `TargetPure`, `Sandboxed` (cached) vs `RunDependent`, `HostEffectful` (uncached). Avoid `str.clear()`, `std.perf.steps()`, and host layers in pure tests.
- **Workspace store cache (`v0.0.23`+):** Default stores live under `<cache>/v1/ws/<key>/f36/` and fetched deps under `<cache>/v1/pkgs/` (not `<repo>/.blood/`); set `BLOOD_DB` outside the checkout when caching a store in CI. `OLDEST_CHECKOUT_PIN` is `0.0.23`.
- **`blood-lint.json`:** `{"lexicon": true}` enables 10 Lexicon rules repo-wide across 25 gate-failing Warning rules (including `diverging_binary_operand` and `bare_interp_access`, catching `"$user.name"` / `"$xs[0]"`) and 37 Advice rules (36 active + 1 retired `silent_vec_append`). `blood lint --fix` covers 4 rules (`redundant_self_copy`, `needless_clone`, `dead_provide_arena`, `needless_get_cloned`; `unmarked_copy` was removed from `--fix` in `v0.0.23`).
