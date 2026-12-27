# Daily launcher workflows

Each procedure below assumes `Sigil.app` is running and summoned with `Cmd+Space`.

## Run exact math, unit, date, timezone, and currency conversions

Type an expression directly in the root search field. Sigil evaluates valid expressions inline and displays a **Calculator** card above the list.

- **Arithmetic and multiplication:** type `12.5 * 4`, `1x1`, `(42 + 8) / 3`, or `1/3 + 1/6`.
- **Trigonometry and constants:** type `sin(30 deg)`, `cos(pi)`, or `sqrt(2)`.
- **Units:** type `100 km in mi`, `72 f in c`, `500 mb in gb`, or `6 ft in cm`.
- **Dates:** type `today + 14 days` or `days until 2027-01-01`.
- **Timezones:** type `3pm tokyo in nyc` or `now in london`. Sigil loads macOS TZif rules on demand from `/usr/share/zoneinfo`.
- **Currency:** type `100 eur in usd` or `50 gbp to jpy`.

Press `Return` while the **Calculator** card is focused to copy the answer and record it in **Calculator History**. Press `Down` to move focus from the **Calculator** card into the result list below.

## Refresh European Central Bank currency rates

Sigil ships with fallback rates and caches fetched rates in SQLite. To fetch fresh rates from Frankfurter (European Central Bank data):

1. Summon Sigil and type `refresh currency`.
2. Select **Refresh Currency Rates** and press `Return`.
3. Watch the footer toast for `RATES UPDATED: ECB <date>`.

If your Mac is offline, Sigil keeps the cached rates and displays `OFFLINE: USING CACHED RATES`.

## Review past calculations

1. Summon Sigil and type `calculator history`.
2. Select **Calculator History** and press `Return`.
3. Type to filter previous expressions or answers.
4. Press `Return` on any row to copy its answer.
5. Press `Esc` to return to the root search bar.

## Browse and paste emoji or symbols

1. Summon Sigil, type `emoji`, and press `Return` on **Emoji & Symbols**.
2. Type keywords (such as `blood`, `check`, or `command`) to filter the 8-column grid.
3. Press `Ctrl+P` to cycle emoji categories.
4. Press `Ctrl+T` to cycle skin tones.
5. Press `Return` to paste into the previous app, or `Ctrl+Return` to copy to the clipboard.

The first paste triggers a macOS **Accessibility** prompt so Sigil can synthesize `Cmd+V` after restoring focus to the previous app.

## Use the Action Panel to pin, reveal, quit, or hide entries

1. Highlight any row in the root list.
2. Press `Cmd+K` or `Ctrl+K` to open the **Actions** overlay.
3. Choose an action with `Up` and `Down` and press `Return`:
	- **Open Application** (`Return`) focuses a running app or launches it.
	- **Open New Window** (`Shift+Return`) launches a second instance.
	- **Reveal in Finder** (`Cmd+Return`) selects the `.app` bundle in Finder.
	- **Quit Application** sends a clean quit to a running app.
	- **Pin to Favorites** or **Unpin** promotes or removes a favorite entry.
	- **Reset Ranking** clears learned frecency for that entry.
	- **Hide from Search** removes the entry from results and shows a footer toast with clickable **Undo** (`Ctrl+T`).

To restore all hidden entries later, run **Unhide All Commands**.

## Search the web with inline argument pills

Sigil includes Google, DuckDuckGo, and GitHub web fallbacks.

1. Type a search query and press `Down` to highlight **Search Google**, **Search DuckDuckGo**, or **Search GitHub**, then press `Return`.
2. To build an explicit argument pill first, highlight a web fallback (or type its alias such as `g`, `ddg`, or `gh`) and press `Tab`.
3. Type your search terms beside the pill and press `Return` to open the URL in your default browser.
4. Press `Esc` to dismiss the pill.

## Filter results by scope or walk search history

- Press `Ctrl+P` in the root bar to cycle scope between all entries, **Apps**, and **Commands**.
- Press `Opt+Up` and `Opt+Down` to walk recent submitted search queries.
- Press `Ctrl+1` through `Ctrl+9` to activate visible entries by slot.

## Reposition or reset the floating panel

- Drag the magnifying glass on the left of the header, the `=` grip on the right of the header, or any empty space in the footer to move Sigil vertically.
- Move within `14pt` of the upper (18%), default (28%), or center snap stops to feel a haptic snap.
- Release the pointer to persist the vertical position in SQLite.
- Double-click the header grab zone to reset to the default 28% vertical position.
