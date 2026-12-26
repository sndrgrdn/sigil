# Sigil Design System

Sigil is a focused, Spotlight-style native macOS launcher rendered with Blood `pkg/ui`. Scope is intentionally lean: Apps, Calculator (arithmetic, units, dates, timezones, and currency), Emoji & Symbols, System Actions, and Web Search. There is no config file or Settings screen; the global hotkey (`cmd+space`) and web fallback URLs are compiled directly into the app.

The visual language matches Gary Carbon Glass (`../gary/DESIGN.md`): compiled-in obsidian dark and warm-porcelain light palettes (zero blue cast, no runtime palette or theme config files), tight panel density, monochrome chrome with a single crimson accent, a native macOS `NSVisualEffectMaterialPopover` backdrop under a vertical Carbon Glass wash, a razor-thin `1pt` outer rim, and a subtle `1pt` inner top specular edge.

## Color & Surface Ladder

Sigil automatically follows macOS Dark and Light appearance (plus Increase Contrast and Reduce Transparency). Interactive fills, borders, and text tokens use opaque sRGB values calibrated to Gary's composited obsidian/warm-bone dark and warm-porcelain light tokens so Blood's Metal linear-light blending stays crisp and WCAG AA legible.

| Token | Dark | Light | Role |
| --- | --- | --- | --- |
| `surface_top` | `#141414` (`0.84` alpha live) | `#FBFAF8` (`0.88` alpha live) | Top stop of vertical Carbon Glass wash |
| `surface_bottom` | `#0C0C0C` (`0.90` alpha live) | `#F5F4F0` (`0.94` alpha live) | Bottom stop of vertical Carbon Glass wash |
| `base` | `#111111` | `#F8F7F4` | Mid opaque fallback for sticky headers |
| `hover` | `#1E1E1D` | `#EDECE9` | Pointer hover row wash and resting calculator card |
| `press` | `#272626` | `#E5E4E1` | Active press fill for rows and controls |
| `selected` | `#252524` | `#E6E5E3` | Selected row and focused calculator card fill |
| `selected_hover` | `#2E2D2D` | `#DEDDDA` | Selected row fill while hovered |
| `elevated` | `#2A2A2A` | `#FFFFFF` | Scope pills, breadcrumb badges, argument pill |
| `overlay` | `#141414` | `#FFFFFF` | Floating Actions popover and Confirm modal |
| `keycap_bg` | `#1F1F1E` | `#EAE9E6` | Keycap chip fill |
| `divider` | `#1D1D1D` | `#E9E8E5` | `1pt` horizontal and vertical hairlines |
| `rim` | `#262625` | `#E0DFDC` | Opaque outer rim in headless mode and floating cards |
| `live_rim` | `#EDECE7` at `0.095` (`0.24` HC) | `#141414` at `0.105` (`0.24` HC) | Live `CAMetalLayer` `1pt` outer rim |
| `specular` | `#FFFFFF` at `0.028` (linear-light calibrated) | `#FFFFFF` at `0.588` (`150/255`) | `1pt` inner top specular edge |
| `row_sel_border` | `#222221` | `#DDDCD8` | Subtle `1pt` rim on selected rows and cells |
| `focus_border` | `#3A3A38` | `#C5C4BF` | Focused calculator card border |
| `primary` | `#EDECE7` | `#141414` | Typed query, selected row title, match highlights, emphasized footer verb |
| `secondary` | `#BDBCB8` | `#4A4A47` | Resting row title, focused calculator eyebrow, badges |
| `quiet` | `#9B9A96` | `#61605B` | SF Symbols, section headers, right metadata, keycap glyphs (WCAG AA) |
| `faint` | `#686868` | `#8A8984` | Empty-field placeholder, unselected row type badge |
| `accent_ink` | `#FF5C6E` | `#C41E35` | Crimson caret focus indicator, destructive actions, error toasts, confirm eyebrow |
| `accent_fill` | `#DC1F3A` | `#C81933` | Crimson Confirm button fill behind white `stamp_ink` |

Increase Contrast raises border, `live_rim`, `quiet`, `faint`, and `accent_ink` tokens (`#FF7887` dark, `#9F1428` light). Reduce Transparency sets `frost_opacity` to `0.003` and switches the vertical gradient stops to `1.0` alpha.

## Geometry & Concentric Shapes

Corners nest concentrically: `5pt` outer list inset + `6pt` row radius inside a `10pt` Carbon Glass panel shell.

- Panel: `660 x 46pt` compact Spotlight bar on an empty root query, expanding downward (top-edge anchored) to `660 x 432pt` when typing or opening sub-screens. `10pt` continuous corner radius (`kCACornerCurveContinuous` live, `.Squircle` headless), `1pt` outer rim, `1pt` inner top specular edge at `y = 1pt`.
- Vertical positioning: dragging the empty header or footer area moves the panel along the vertical axis with `14pt` magnetic snaps (upper `0.18` from top, default `0.28` from top, and vertically centered) plus haptic feedback on snap entry. Position persists in SQLite (`app_prefs.vertical_position`); double-clicking the header resets to `0.28`.
- Header: `46pt` height, `8pt` horizontal padding, `5pt` vertical padding, `28 x 34pt` left grab slot (`16pt` icon box, `13.5pt` glyph), `15pt` regular SF Pro search input (`34pt` height), `24 x 34pt` right grip slot (`equal` SF Symbol).
- List: `350pt` viewport height (`270pt` when Calculator hero is visible), `5pt` horizontal list padding, `4pt` vertical list padding.
- Section header: `24pt` height, `8pt` horizontal padding, `11pt` medium `quiet` label.
- Row: `34pt` height, `6pt` radius, `8pt` horizontal padding, `8pt` gap, `20 x 20pt` app icon slot (`18 x 18pt` / `13.5pt` glyph for SF Symbols), `12.5pt` title (`400` resting, `500` selected, `600` match highlight), `11pt` right metadata badge.
- Running indicator: `3.5 x 2.5pt` rounded pill centered `1.5pt` below the app icon inside the `20pt` icon stack.
- Calculator hero: `80pt` total (`70pt` card height, `7pt` radius, `5pt` outer inset, `12 x 10pt` inner padding, `22pt` tabular monospace answer, `11pt` labels and detail).
- Action panel: `256pt` wide, `10pt` radius, `5pt` padding, `28pt` rows with `6pt` radius and `7pt` horizontal padding, `12.5pt` labels.
- Emoji picker: 8-column grid, `10 x 6pt` padding, `74 x 58pt` cells with `6pt` radius, `28pt` transparent preview bar on the Carbon Glass wash.
- Confirm modal: `360pt` wide, `10pt` radius, `16 x 14pt` padding, `11pt` semibold `accent_ink` eyebrow, `12.5pt` prompt.
- Footer: `34pt` height directly on the Carbon Glass wash (no separate trench fill), `12pt` horizontal padding, `1 x 12pt` `divider` separators between action groups.
- Keycap chips: `18 x 18pt` (`Hug` with `5pt` horizontal padding for `Tab` and `Esc`), `4pt` radius, `1pt` `keycap_border`, `10.5pt` medium `quiet` glyph.

## Monochrome Chrome & Semantic Error Policy

All navigation, search, and selection chrome stays monochrome like Gary's Carbon Glass panels:
- Fuzzy-match highlights use `ui_semibold` weight in `primary` (`#EDECE7` dark, `#141414` light).
- Active argument pill uses `elevated` with a `1pt` `rim` border and `primary` text.
- Selected rows use `selected` with a `1pt` `row_sel_border`.

Reserve crimson (`accent_ink` / `accent_fill`) strictly for focus indicators and real destructive/error states:
- Search input caret (`accent_ink`)
- Destructive action labels in the Action panel
- Error toasts in the footer
- Confirm modal eyebrow and destructive Confirm button (`accent_fill`: `#DC1F3A` dark / `#C81933` light)

## Typography

One family (`SF Pro`) with three weights (`400`, `500`, `600`) plus tabular monospace (`FACE_TABULAR_MONO`) for calculator readouts and history answers.

## Scrolling

- Root virtual list (`v.list("results", ...)`) handles trackpad/wheel deltas via `v.on_input` -> `.ScrollList { dy_16 }` -> `s.list.scroll_by(...)` without calling `sync_vlist` so scrolling never snaps back until keyboard navigation or query changes.
- Secondary screens (`CalculatorHistory`, `EmojiPicker`) use native `v.scroll(...)` containers beneath pinned headers.

## `pkg/ui` Invariants

- **`v.field` placeholder dimming:** `pkg/ui` paints placeholder text with `Style.color`. Every `v.field` call must switch to `ss.search_empty` (`color: t.faint`) when the bound value is empty, and `ss.search` (`color: t.primary`) once text is present.
- **SF Symbol tinting:** `v.system_symbol(..., .StyleInk)` resolves through `StyleId.none()` and draws pure white. Every `v.system_symbol` call must pass `.Color { color: ... }` (`t.primary` when selected, `t.quiet` otherwise).
- **FloatingPanel Carbon Glass & corner clipping:** On the live macOS window, `frame` renders `radius: 0`, `border_w: 0` while `bg_grad` paints the translucent vertical `QUAD_GRADIENT` wash over `NSVisualEffectMaterialPopover`. `Theme.glass_knobs` keeps `frost_opacity > 0.002` so `pkg/ui`'s `apply_glass` hides the opaque `content_bg`, and `sigil.macos.style_panel_border` configures `NSVisualEffectMaterialPopover`, continuous corner clipping (`kCACornerCurveContinuous`), and the `1pt` alpha rim directly on the `CAMetalLayer`. Headless screenshots keep `radius: PANEL_RADIUS`, `border_w: 1.0`, and opaque gradient stops when `s.headless` is true.
- **`QUAD_GRADIENT` border/shadow separation:** Floating cards (`ap_card`, `cf_card`) use `bg: .Some(t.overlay)` rather than `gradient` so both `1pt` `rim` border and drop shadow render cleanly. The root `frame` separates border/clip from child `bg_grad`.
