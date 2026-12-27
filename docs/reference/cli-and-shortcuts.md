# Shortcuts, CLI flags, and paths

Reference for Sigil's compiled-in keyboard bindings, command-line options, built-in entries, SQLite tables, and filesystem locations.

## Global hotkey and Hyper Key

| Shortcut | Action |
| --- | --- |
| `Cmd+Space` | Toggle Sigil panel visibility on the active display under the pointer |
| `Caps Lock` (hold) | Remapped to `F18` via IOKit `UserKeyMapping` and translated to `Ctrl+Opt+Cmd` (`Hyper`, leaving `Shift` independent) |
| `Hyper+Return` | Launch or focus Rex (`com.superlogical.rex`) |
| `Hyper+Shift+\` | Launch or focus 1Password (`com.1password.1password`) |
| `Hyper+Shift+A` | Launch or focus Amp (`com.ampcode.amp.macos`) |
| `Hyper+Shift+B` | Launch or focus Sand (`com.anysphere.sand`) |
| `Hyper+Shift+E` | Launch or focus Helium PWA (`net.imput.helium.app.fmgjjmmmlfnkbppncabfkddbjimcfncm`) |
| `Hyper+Shift+G` | Launch or focus GitHub Desktop (`com.github.GitHubClient`) |
| `Hyper+Shift+M` | Launch or focus Apple Music (`com.apple.Music`) |
| `Hyper+Shift+Return` | Launch or focus Helium (`net.imput.helium`) |
| `Hyper+Shift+X` | Launch or focus Helium PWA (`net.imput.helium.app.lodlkdfmihgonocnmddehnfgiljnadcf`) |
| `Hyper+Shift+Y` | Launch or focus Helium PWA (`net.imput.helium.app.agimnkijcaahngcdmfeangaknmldooml`) |

Hyper Key and direct app-launch shortcuts require macOS Accessibility permission for `Sigil.app`. `Cmd+Space` continues to work independently via Carbon hotkey registration.

## Root search shortcuts

| Shortcut | Action |
| --- | --- |
| `Down`, `Ctrl+N`, `Ctrl+J` | Select next row (or move from Calculator card into the list) |
| `Up` | Select previous row |
| `Return` | Activate selected entry, copy focused Calculator answer, or run argument pill |
| `Shift+Return` | Launch a new application instance |
| `Cmd+K`, `Ctrl+K` | Open or close the **Actions** panel for the selected entry |
| `Ctrl+P` | Cycle scope filter (all entries, **Apps**, **Commands**) |
| `Tab` | Enter an inline argument pill for a highlighted web fallback |
| `Ctrl+1` through `Ctrl+9` | Activate visible list entry 1 through 9 |
| `Opt+Up`, `Opt+Down` | Walk previous and next submitted search queries |
| `Ctrl+T` | Trigger the active footer toast Undo action |
| `Esc` | Close active overlay, clear argument pill, clear query, or hide panel |

## Emoji picker shortcuts

| Shortcut | Action |
| --- | --- |
| `Left`, `Right`, `Ctrl+N` | Move selection horizontally across the 8-column grid |
| `Up`, `Down` | Move selection by one row |
| `Ctrl+P` | Cycle emoji category filter |
| `Ctrl+T` | Cycle skin-tone modifier |
| `Return` | Paste selected emoji or symbol into the previous app |
| `Ctrl+Return` | Copy selected emoji or symbol to the clipboard |
| `Esc` | Return to root search |

## Pointer interactions

| Gesture | Target | Action |
| --- | --- | --- |
| Click | Row, Calculator card, Emoji cell, Action row, Breadcrumb, Undo | Activate target |
| Trackpad or wheel scroll | Results list, Calculator History, Emoji grid | Scroll viewport |
| Drag vertically | Left header search icon, right header `=` grip, or empty footer | Reposition panel vertically with `14pt` magnetic snaps (18%, 28%, center) |
| Double-click | Header grab zones | Reset panel vertical position to 28% |

## CLI flags

Run flags against `build/sigil` or `build/Sigil.app/Contents/MacOS/Sigil`.

| Flag | Arguments | Behavior |
| --- | --- | --- |
| `--show` | none | Open the panel immediately on launch |
| `--query` | `<text>` | Seed the initial search query |
| `--scope` | `apps` or `cmds` | Start with the **Apps** or **Commands** scope filter |
| `--actions` | none | Open the **Actions** overlay on the initial selection |
| `--emoji-picker` | none | Open directly into **Emoji & Symbols** |
| `--calc-history` | none | Open directly into **Calculator History** |
| `--light` | none | Force light appearance for headless screenshot captures |
| `--seed-demo` | none | Load deterministic demo catalog personalization without touching the user database |
| `--db` | `<path>` | Override the SQLite database path |
| `--screenshot` | `<path.png>` | Render one Retina 2x headless frame to `<path.png>` and exit |
| `--diff-png` | `<expected.png> <actual.png>` | Compare two PNG files pixel-by-pixel and exit `0` if within tolerance |
| `--diff-tol` | `<0..255>` | Channel tolerance for `--diff-png` (default `2`) |
| `--bench-open` | none | Measure 10 headless open frames and print median and p95 microseconds |

## Built-in commands, web fallbacks, and system actions

| Entry ID | Title | Kind | Notes |
| --- | --- | --- | --- |
| `cmd:emoji_picker` | Emoji & Symbols | Built-in command | Opens the emoji and symbol grid |
| `cmd:calc_history` | Calculator History | Built-in command | Opens saved calculator results |
| `cmd:refresh_rates` | Refresh Currency Rates | Built-in command | Fetches ECB rates from Frankfurter in a background worker |
| `cmd:unhide_all` | Unhide All Commands | Built-in command | Restores all hidden catalog entries |
| `cmd:reset_ranking` | Reset Frecency Ranking | Built-in command | Prompts for confirmation before clearing frecency and learned terms |
| `web:google` | Search Google | Web fallback | Alias `g`, `https://www.google.com/search?q={query}` |
| `web:duckduckgo` | Search DuckDuckGo | Web fallback | Alias `ddg`, `https://duckduckgo.com/?q={query}` |
| `web:github` | Search GitHub | Web fallback | Alias `gh`, `https://github.com/search?q={query}` |
| `sys:toggle_dark_mode` | Toggle Dark Mode | System action | Toggles macOS Dark Mode and refreshes panel appearance |
| `sys:lock_screen` | Lock Screen | System action | Locks the macOS session |
| `sys:sleep` | Sleep | System action | Puts the Mac to sleep |
| `sys:empty_trash` | Empty Trash | System action | Prompts for confirmation before emptying Trash |
| `sys:volume_up` | Volume Up | System action | Raises system output volume |
| `sys:volume_down` | Volume Down | System action | Lowers system output volume |
| `sys:toggle_mute` | Toggle Mute | System action | Toggles system output mute |
| `sys:audio_output` | Audio Output | System action | Opens Sound output settings |
| `sys:open_bluetooth` | Bluetooth Settings | System action | Opens Bluetooth settings |
| `sys:open_wifi` | Wi-Fi Settings | System action | Opens Wi-Fi settings |
| `sys:open_system_settings` | System Settings | System action | Opens System Settings |
| `sys:open_sound_settings` | Sound Settings | System action | Opens Sound settings |
| `sys:open_display_settings` | Display Settings | System action | Opens Displays settings |
| `sys:open_keyboard_settings` | Keyboard Settings | System action | Opens Keyboard settings |
| `sys:open_privacy_settings` | Privacy & Security | System action | Opens Privacy & Security settings |

## Identity, paths, and SQLite schema

| Item | Value |
| --- | --- |
| App bundle | `Sigil.app` (`com.sndrgrdn.sigil`) |
| Minimum macOS | macOS 15.0 on Apple Silicon (`arm64`) |
| Data directory | `~/Library/Application Support/sigil/` (mode `0700`) |
| Database path | `~/Library/Application Support/sigil/sigil.db` (mode `0600`, WAL + `fullfsync=ON`) |
| Schema version | `6` |

SQLite tables managed by `sigil.store`:

| Table | Purpose |
| --- | --- |
| `meta` | Stores `schema_version` |
| `frecency` | Per-entry exponential decay anchors and last open timestamp |
| `learned_terms` | Query-to-entry associations promoted when you pick a result |
| `entry_prefs` | Per-entry `alias`, `pinned`, and `hidden` flags |
| `search_history` | Last 50 submitted queries |
| `calc_history` | Last 100 copied calculator evaluations |
| `currency_rates` | Cached EUR-base ECB exchange rates and fetch timestamp |
| `emoji_usage` | Emoji use counts and recency timestamps |
| `app_prefs` | Key-value preferences (`emoji_skin_tone`, `vertical_position`) |
