# Sigil Glossary

Canonical terms for the Sigil launcher. Use these exact names in code, documentation, and tests.

- **Action**: A primary or secondary operation on the selected Entry (Open Application, Open New Window, Reveal in Finder, Quit Application, Pin to Favorites, Reset Ranking, Hide from Search). _Avoid_: Verb, Handler.
- **ActionPanel**: The `Cmd+K` or `Ctrl+K` overlay listing available Actions for the selected Entry. _Avoid_: ContextMenu, CommandMenu.
- **ArgumentPill**: An inline typed argument badge shown beside a WebFallback after pressing `Tab` so you can type query terms before opening the URL. _Avoid_: ArgChip, ParamBox.
- **Catalog**: The complete in-memory collection of searchable items gathered from all active Sources, stored in `@derive(std.SoA)` columns. _Avoid_: Registry, IndexDump, MasterList.
- **Channel**: One scored field contributing to root-search ranking (`title`, `subtitle`, `bundle_id`). _Avoid_: FieldWeight, Bucket.
- **Effect**: A pure data value returned by `Launcher.step` describing imperative work for the shell to run (`ShowWindow`, `HideWindow`, `LaunchApp`, `CopyToClipboard`, `SaveFrecency`). _Avoid_: SideEffect, Event (reserved for OS inputs).
- **Entry**: A single selectable row in the root results list or a sub-screen, identified by an `EntryId`. _Avoid_: ItemRow, Candidate, Option (collides with `Option<T>`).
- **EntryId**: Stable string key uniquely identifying an Entry across refreshes (for example `app:com.apple.Safari`, `cmd:emoji_picker`, `sys:lock_screen`, or `web:google`). _Avoid_: Slug, Key, Handle.
- **FocusReturn**: Restoring keyboard focus to the previously active macOS application via `hide_to_app` when the panel closes or pastes an emoji. _Avoid_: RefocusHack, AppRestore.
- **Frecency**: Combined frequency and recency score persisted in `sigil.store` to promote Entries you open often or recently. _Avoid_: Popularity, HeatScore.
- **LearnedTerm**: An automatic query-to-entry association stored when you type a query and activate an Entry (for example `saf` mapping to Safari). _Avoid_: Shortcut (reserved for hotkeys), Hint.
- **Screen**: The active view state of `Launcher` (`Root`, `CalculatorHistory`, `EmojiPicker`, `Confirm`). _Avoid_: Page, Route, Modal (except in confirmation UI copy).
- **Source**: A producer that supplies Entries to the Catalog (applications, built-in commands, system actions, web fallbacks). _Avoid_: Plugin, Provider, Extension.
- **ThemePalette**: The compiled-in obsidian dark or warm-porcelain light color tokens applied to `pkg/ui` views and `NSVisualEffectMaterialPopover` styling. _Avoid_: Skin, ColorScheme.
