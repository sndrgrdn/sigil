# Get started with Sigil

In this tutorial, you build `Sigil.app` from source, launch it, summon the compact bar with `Cmd+Space`, open an application, run an inline conversion, and position the panel on your display.

## Prerequisites

- An Apple Silicon Mac running macOS 15 or later.
- Xcode Command Line Tools.
- [Blood](https://github.com/anomalyco/blood) `0.0.23` on your `PATH`.
- [`just`](https://github.com/casey/just).

## 1. Check and build Sigil

Clone the repository and run the verification suite from the repository root:

```sh
git clone https://github.com/sndrgrdn/sigil.git
cd sigil
just verify
```

`just verify` runs `blood check`, `blood test`, and `blood lint pkg/sigil apps/`. All 47 tests pass with 0 lint findings.

Build and sign the release bundle:

```sh
just bundle
```

This command writes a signed Apple Silicon app bundle to `build/Sigil.app` and verifies that the binary links only `/System/Library/` and `/usr/lib/` libraries.

To install the bundle into `/Applications/Sigil.app` with profile-guided optimization, run `just install` instead.

## 2. Launch Sigil and resolve hotkey conflicts

Open the signed app bundle:

```sh
open build/Sigil.app
```

The compact `660x46pt` search bar opens centered on the display under your pointer. Sigil hides its Dock icon and runs without a menu bar item.

Sigil registers `Cmd+Space` globally. If macOS Spotlight or another daemon already claims `Cmd+Space`, Sigil shows `Hotkey ⌘SPACE unavailable` in the footer toast. Disable Spotlight's shortcut in **System Settings > Keyboard > Keyboard Shortcuts > Spotlight** before launching Sigil so `Cmd+Space` toggles the panel.

## 3. Search and open an application

1. Press `Cmd+Space` to summon Sigil.
2. Type `saf`.
3. The panel expands downward from its top edge to `660x432pt` and highlights **Safari** with matching characters emphasized.
4. Press `Return` to open or focus **Safari**.

Sigil hides and returns keyboard focus to the opened app. Press `Esc` from any empty root bar to close Sigil and return focus to the previous app.

## 4. Evaluate an inline calculation

1. Press `Cmd+Space` to summon Sigil.
2. Type `100 km in mi`.
3. A **Calculator** card appears above the results list showing `62.137119 mi` and `100 km -> mi`.
4. Press `Return` to copy `62.137119 mi` to the clipboard and save the entry to **Calculator History**.

## 5. Open the emoji picker

1. Press `Cmd+Space` and type `emoji`.
2. Select **Emoji & Symbols** and press `Return`.
3. Type `rocket` or move through the 8-column grid with the arrow keys.
4. Press `Return` to paste the selected emoji into the previous app (macOS prompts for **Accessibility** permission the first time Sigil sends `Cmd+V`), or press `Ctrl+Return` to copy it without pasting.

## 6. Position the panel vertically

Drag the search icon on the left side of the header, the `=` grip on the right side of the header, or any empty footer area up or down.

Sigil snaps magnetically within `14pt` of three vertical stops (18% from the top, 28% default, and vertically centered) with haptic feedback and saves the position to SQLite. Double-click the header grab area to reset to the default 28% stop.

## Next steps

- Follow [Daily launcher workflows](../how-to/daily-workflows.md) for actions, currency rate refreshes, and web argument pills.
- Look up every shortcut and CLI flag in [Shortcuts, CLI flags, and paths](../reference/cli-and-shortcuts.md).
- Read [Design decisions](../explanation/design-decisions.md) to understand how the launcher core and native Metal UI work.
