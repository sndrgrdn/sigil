# Sigil Visual Language and Motion Design

Combines the visual DNA of **Blood** (`blood.svg`, `ui.tokens` OKLCH palette) and **Carapace** (obsidian monolith, crimson focal stamps, subtle film grain) with **Emil Kowalski's design engineering principles** and **Apple's Fluid Interfaces** guidance, mapped directly onto Blood `0.0.23` `pkg/ui`.

## 1. Visual Language: Obsidian and Blood

### Palette tokens

Both themes respect WCAG contrast checked automatically by `ui.tokens.{relative_luminance, contrast_ratio, meets_aa, meets_aaa}` and `ui.lint_contrast`. Pre-composite translucent surface steps with `ui.Color.over_srgb` / `mix_srgb` because Metal blends in linear light (`MTLPixelFormatBGRA8Unorm_sRGB`).

**Dark theme ("Blood Obsidian", default):**

| Role | Hex | Source / usage |
| --- | --- | --- |
| Arterial crimson | `#DC1F3A` | Blood `blood.svg` mark and Carapace accent; matched chars, selection arrow, primary stamp, footer dot, corner crop ticks |
| Venous crimson | `#8C0A17` | Perimeter hairline (`0.70`), header/footer dividers (`0.45..0.55`), secondary keycap borders |
| Base obsidian | `#090909` | Dead-matte Carapace obsidian ground (opaque `1.0`, zero milky blur) |
| Footer strip | `#0D0C0C` | Slightly recessed matte footer bar |
| Elevated surface | `#141213` | Secondary sharp keycaps and overlays |
| Selected row | `#1A1315` | Charred obsidian with subtle venous warmth (zero blue-slate tint) |
| Primary bone | `#ECE8E1` | Search input and selected row title |
| Secondary bone | `#C4BFB7` | Unselected row titles and keycap text |
| Quiet ash | `#8E8A84` | Selected tags and metadata (WCAG AA `> 5.5:1` on `#090909`) |
| Faint ash | `#6E6A64` | Section eyebrows (`// APPLICATIONS`, `// MATCHES`) and counters |
| Stamp ink | `#090909` | Obsidian bold uppercase ink on `#DC1F3A` arterial stamp (exact Carapace & Blood `Search.css` stamp) |

**Light theme ("Bone and Ink"):**

| Role | Hex | Source / usage |
| --- | --- | --- |
| Arterial crimson | `#C51B33` | Primary accent and stamp fill |
| Surface ladder | `#F4F1EC` / `#EAE4DC` / `#ECE7E0` / `#E8DFDF` | Warm archival paper surfaces |
| Primary / secondary / quiet ink | `#0D0C0C` / `#2D2A28` / `#595550` | High-contrast ink hierarchy |

### Signature visual details

- **Dead-matte obsidian with Metal grain and crop ticks:** Custom Metal fragment shader (`blood_mac_register_material`, slot 1) renders subtle 35mm monochrome film grain, faint venous top-left radial bloom, 1pt venous perimeter hairline, and Carapace's four arterial `#DC1F3A` rectilinear corner crop ticks (`12pt` x `1.5pt`, inset `7pt`) directly on the sharp `radius: 0.0` root quad.
- **Bundled typography (`Resources/Fonts/`):** SIL OFL `openmono-kinky-400.ttf` (body, search input, counts) and `openmono-brand-700.ttf` (eyebrows, selected titles, matched chars, keycaps). `anton.ttf` remains bundled for splash/marketing surfaces.
- **Minimal chrome, strict `18pt` left gutter:** No header prompt glyph, no header wordmark, no left row selection rail, and no footer brand text. Search text, section eyebrow (`// APPLICATIONS`), row icons, and the `5x5` crimson footer dot all align cleanly on the `18pt` left edge.
- **Inverted crimson monospace stamps:** `#DC1F3A` fill with `#090909` bold uppercase ink (`↵ OPEN`), paired with sharp venous-bordered secondary keycaps (`SHIFT+↵ NEW`, `ESC ×`).
- **Character-level crimson match highlights:** Matched query characters render bold in arterial `#DC1F3A` inline inside result titles (mirroring Blood's `Search.css`).
- **App icon direction:** Matte obsidian macOS squircle with a faint crimson rim and an etched dark-iron geometric sigil inlaid with a subtle crimson vein (sibling to Carapace's obsidian nautilus).

### Typography

- **Body & search:** `OpenMonoKinky-Regular` (`15.5pt` search, `13.5pt` rows, `10pt` counters/footer).
- **Bold & stamps:** `OpenMono-Bold` (`13.5pt` selected rows & matched chars, `10pt` eyebrows/tags/keycaps, `10.5pt` primary stamp).
- **Display mark (reserved):** `Anton-Regular` (`anton.ttf`) for splash/branding surfaces outside the main search bar.
- **Optical centering:** Apply `Style.text_trim: .Cap` on pills, badges, keycaps, and single-line rows.
- **Detail-pane readability:** Cap prose width around `65ch` in Clipboard text previews and script outputs.

### Accessibility and fallbacks

- **Reduce Motion:** Map macOS Reduce Motion to `Scene.prefer(.Reduced)` (or `.Instant`), dropping slides and springs while keeping subtle opacity/color cues.
- **Reduce Transparency:** Turn `Window.set_glass` off and render crisp solid obsidian (`#0F1216`) or bone (`#F4F7FB`) surfaces.
- **Increase Contrast:** Upgrade hairline borders to `BORDER_FOCUS` (2 pt) and ensure all text/ground pairs pass `ui.tokens.meets_aaa` (or `meets_aa` minimum) via `ui.lint_contrast`.

## 2. Motion and Interaction Rules (Emil Kowalski + Apple Fluid Interfaces)

### Rule 1: Zero animation on 100+/day keyboard actions

| Frequency | Sigil interaction | Motion decision |
| --- | --- | --- |
| 100+/day | Open/close Sigil (`Option+Space`, `Esc`) | **No animation. Single-frame `set_visible`.** |
| 100+/day | Typing queries, filtering results | **No animation. No debounce. `Style.snap_children: true`.** |
| 100+/day | Arrow-key row selection, `Ctrl+1..9`, `Return` launch | **No animation. Immediate visual commit.** |
| Occasional | `Ctrl+K` Action Panel open/close | Origin-aware `scale(0.95) + opacity`, `< 150 ms` `ui.motion.SNAP` / ease-out; exit faster than enter. |
| Occasional | Confirmation modal | Centered origin, `scale(0.95) + opacity`, `~160 ms` ease-out. |
| Occasional | Footer toast (Undo / Error) | Same-edge enter/exit, interruptible, auto-dismiss paused on hover. |
| Pointer | Button / row press | Immediate highlight on pointer-down (never wait for mouse-up) with `scale(0.97)` (`100–160 ms`). |

Never animate from `scale(0)`. Nothing in the physical world appears from zero size.

### Rule 2: Interruptibility and state immediacy

- **State changes on the keypress/click, never when an animation ends.** Animations reflect state; they never gate or delay input.
- **Never add `isAnimating` guards** that swallow `Esc`, rapid toggles, or quick tab switches.
- **Animate from the live presentation value**, using `pkg/ui` springs (`View.spring`, `Style.transition: .Curve(...)`) so rapid reversals preserve velocity and never snap or restart from zero.
- **Test interruptions intentionally:** open/close `Ctrl+K` at 30% and 70% progress, toggle 5 times in a second, hit `Esc` mid-transition, and click outside while closing.

### Rule 3: Spatial consistency and origin awareness

- The `Ctrl+K` Action Panel scales from the bottom-right footer trigger where the Actions badge lives.
- Modals (Delete All confirmation, Shut Down confirmation) stay centered.
- Toasts enter and dismiss along the same bottom edge.
- Submenu navigation (`Clipboard History`, `Emoji & Symbols`, `Switch Theme`) keeps the search bar anchored in place and transitions content cleanly without hiding the input.

### Rule 4: Haptics with restraint (`Window.haptic`)

Follow Apple's three audio-haptic rules (causality, same-frame harmony, utility):

- Fire `HAPTIC_GENERIC` or `HAPTIC_ALIGNMENT` only on meaningful commits: copy/paste completion, destructive confirmation, pin toggle, or error feedback.
- Fire on the exact same frame as the visual confirmation.
- Never fire haptics on typing, filtering, or arrow-key row navigation.

### Rule 5: Small details that compound

- **Timestamps:** Relative (`"2m ago"`, `"Yesterday"`) for the first 7 days, then switch to absolute dates in Clipboard History.
- **Pluralization:** Always format singular/plural cleanly (`"1 item"` vs `"2 items"`).
- **Focus return:** Restoring focus to the previously active macOS app (`Window.hide_to_app(prev_pid)`) happens cleanly on the hide frame with zero lingering flicker.
- **Automated visual QA:** Every UI phase adds headless `ui.audit_frame_panes`, `ui.lint_contrast`, and (Phase 7) `Window.screenshot` + `pkg/image.diff` golden checks.
