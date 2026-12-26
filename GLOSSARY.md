# Sigil Glossary

Canonical terms for the Sigil launcher. Use these exact names in code, docs, and tests.

- **Catalog**: The complete in-memory collection of searchable items gathered from all active sources. _Avoid_: Registry, IndexDump, MasterList.
- **Source**: A producer that supplies entries to the Catalog (applications, system actions, built-in commands, script commands, web fallbacks). _Avoid_: Plugin, Provider, Extension (reserved for external JS runtimes not built here).
- **Entry**: A single selectable row inside a screen or the root search results, identified by an `EntryId`. _Avoid_: ItemRow, Candidate, Option (collides with `Option<T>`).
- **EntryId**: Stable string key uniquely identifying an entry across refreshes (for example `app:com.apple.Finder` or `builtin:clipboard-history`). _Avoid_: Slug, Key, Handle.
- **Channel**: One scored field contributing to root-search ranking (`title`, `alternate`, `subtitle`, `keyword`, `bundle_id`). _Avoid_: FieldWeight, Bucket.
- **Frecency**: Combined frequency and recency score persisted in `sigil.store` to rank items a user opens often or recently. _Avoid_: Popularity, HeatScore.
- **LearnedAlias**: An automatic query-to-entry association learned when a user types a query and picks an entry (for example `ff` mapping to Firefox). _Avoid_: Shortcut (reserved for hotkeys), Hint.
- **Screen**: The active view state of the launcher (`Root`, `ClipboardHistory`, `EmojiPicker`, `CalculatorHistory`, `Confirm`). _Avoid_: Page, Route, Modal (except for confirmation UI phrasing).
- **Action**: A secondary or primary operation that can run on the selected entry (Open, Open New Window, Copy, Paste, Pin, Delete, Hide). _Avoid_: Verb, Handler.
- **ActionPanel**: The `Ctrl+K` overlay listing all available actions for the currently selected entry. _Avoid_: ContextMenu, CommandMenu.
- **Effect**: A pure data value emitted by `Launcher.step` describing work for the imperative shell to execute (`ShowWindow`, `HideWindow`, `LaunchEntry`). _Avoid_: SideEffect, Event (reserved for inputs from the OS).
- **ClipItem**: A deduplicated clipboard history record stored in `sigil.store`, with large payloads (`>= 30 KiB` or images) stored as content-addressed blobs. _Avoid_: ClipEntry, PasteRecord.
- **ScriptCommand**: A local executable script with Raycast-compatible header metadata discovered from `~/.config/sigil/script-commands`. _Avoid_: Macro, CustomPlugin.
- **ArgumentPill**: An inline typed input slot (`text`, `password`, `dropdown`) rendered beside a command or web fallback before execution. _Avoid_: ArgChip, ParamBox.
- **FocusReturn**: Restoring keyboard focus to the previously active macOS application via `hide_to_app` and `launch_prev_pid` when the launcher closes or pastes. _Avoid_: RefocusHack, AppRestore.
- **ThemePalette**: The resolved color tokens applied to `pkg/ui` views and `Window.set_glass` appearance, driven by macOS light/dark polarity and TOML themes. _Avoid_: Skin, ColorScheme (use `ThemePalette` in Blood types).
