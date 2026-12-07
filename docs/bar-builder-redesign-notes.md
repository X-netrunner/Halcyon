# Bar builder redesign: notes

## Changed files (quickshell/island/)
- **BarLayout.js**: instance keys (`id`, `id#2`, ...). New: `baseOf, parseKey, keyFor, newKey, insert, count, hasId, keys, detach, setRoom, roomOf, roomMax, setStretch, stretchOf, spareOf, growsItself`. `normalize()` no longer de-duplicates by id: it validates the catalog id before the `#`, keeps every saved key, and gives a repeated key the next free copy number. Old layouts (no `#`) come out unchanged. `pads` and the new `stretch` map are per instance and kept only for elements on the bar. `remove` forgets the room of the removed instance, `place/hop/bestMove` keep it. `add()` moves/places an exact key; `insert()` makes a new copy.
- **BarSlot.qml / CustomBar.qml**: slots take instance keys; the visualizer gets `stretch` and `Visualizer.extra`. `liveStats` uses `BL.hasId`.
- **Visualizer.qml**: `extra` (px). Whole pairs of extra bars are added, the remainder widens the spread, the six samples are blended across the bars. `extra: 0` is identical to before (70 px, 6 bars per half).
- **BarBuilderWindow.qml** (rewritten): Preview, Placer grid, four menus, Ready row, Fine-tune panel on the right (header button). Click-then-click and drag placement, duplicates, right-click removes, pull either end (+N cells), hover hints only. No "Not on the bar" shelf, no explanatory text.
- **BbMenu.qml** (new, drop-down opens upward over the grid), **BbChip.qml** (icon tile), **BbMock.qml**, **BbPlaced.qml**, **BbPreview.qml** (top strip of your wallpaper, soft gradient fallback, no caption), **BbEmptyZone.qml**.
- **Battery**: mock now uses the real `BatteryIcon` (horizontal pill with terminal), also in the rail status stack. Logo and Power got real mocks (they had none).
- **Settings.qml**: passes `wallpaperPath` to the window. **shell.qml**: Num Lock watch and rail logo/power checks read the base id. **BarBuilder.qml**: wording.
- **tests/bar-layout.test.js**: duplicate, resize, stretch, old-layout and round-trip cases.

## Behaviour notes
- Room = per side, 4 px steps (one 8 px cell along the bar). Other elements: space around them. Music: `stretch`. Old padding saved on a visualizer stays padding.
- Fish/launcher: nothing in `config/`, `scripts/` or the launcher reads `barLayout` (only `halcyon-looks.py` copies it as opaque JSON), so no change was needed there.
- Nothing is loaded while closed: mocks, wallpaper image and the demo timer are gated on `open`.

## Not tested
- No Qt/Quickshell here: QML was **not run**. Only `node tests/bar-layout.test.js` and `node tests/qml-types.test.js` pass (plus the other node tests).
- I could not open your mockup link (JS-rendered), so the layout follows the written spec.

## Unsure
- Glyph 0xF062E (Fine-tune button) and the vertical-bar fit on small screens (preview + grid + ready row) need a look.
- Visualizer rotated on side bars in the grid/preview.
- Menus open upward; the click-away closing relies on presses inside the card.
- Ready tiles show a "placed" dot, no count.

## Round 2 fixes
- **Hover flicker**: the x button and end handles sat on top of the mouse area, so reaching them ended the hover. Hover is now tracked on the whole element (`HoverHandler`).
- **Preview capsules / rail bar**: the preview and grid now use the real bar's fill (`CustomBar.fillCol`), so a rail strip is dark like on the screen; a rail is drawn at its real thickness with 40 px capsules and air inside them. Left/right rails in the preview are still approximate.
- **Notification trigger in a corner**: the trigger window (`Notifs.qml`) shares the Top layer with the bar, which won the corner. It is now on the Overlay layer (still with the border off), and its mask is only the trigger and cards. A bar element exactly under the 22 px corner spot is no longer clickable there.
- **Music visualizer opens the dashboard**: click toggles the media page, resting the pointer on it for 350 ms opens it, from any direction and also on a rail (`musicClicked` / `musicHover` in `CustomBar.qml`, `musicTap()` in `shell.qml`). Not run on a real session.

## Round 3
- **Monotone icons removed** again (layout field, toggle, colours; nothing left of it).
- **Preview vs real bar**: the real bar was forced to a rail whenever Settings > Bar style was "Rail", even when the builder's Style menu (the layout) said Notch/Island, so the preview showed one bar and the desktop another (tight rail icon stack, split pills). `CustomBar.qml` now takes its shape from the layout only (`shape: lay.shape`), as the preview does. `Settings.qml` `bl:isRail` follows the layout shape too. Choosing Rail in Settings still sets the layout to a rail (shell.qml).
- Side effect (wanted): with the forced rail gone, `railOn` is false for a non-rail layout, so hovering the bar opens the dashboard pages again.

## Round 4
- Hover no longer opens the dashboard from the custom bar / rail: the bar-hover timer in `shell.qml` skips those bar styles, and the visualizer's hover trigger is removed. The dashboard comes from the wake spot at the top middle of the screen. A click on the visualizer still toggles the media page (say if you want that removed too). The Notch bar's own hover setting is unchanged.

## Round 5: calm top bar
- **Even spacing** (`BarLayout.js resolve`): one unit of air `u = barH x 0.5` (x 0.7 spacious) is the gap between elements, between the three places and around the middle (all were 5 / 10 / 10 / 10 px before). The ends get 1.5 u, the dots inside one widget `inner` (0.2 barH). Typed Between / Centre gap / From the edge still win. `CustomBar.innerGap` uses `sp.inner`.
- **Accent only** (`CustomBar.qml`, `Visualizer.qml`, `BarSlot.qml`, `StatusRing.qml`, builder mocks): `ac` (lit, icons) and `ink` (the other accent: text, charging, low battery, hot readings). No green / red / amber, no white or grey text. Power is the accent, the stats turn `ac` above 75 %, the visualizer takes `tint: win.ac`, rail capsules are an accent wash. `StatusRing` got `goodCol` / `lowCol` (defaults unchanged for NotchBar).
- **Status stack** (`cStatus`): Num Lock, Caffeine, Wi-Fi, Bluetooth and battery as one group on EVERY bar shape: one icon size (`stackPx`), one cell (`stackCell`), one gap (`stackGap`), one hue; battery % beside the pill when "battery %" is on. The round ring is still there with `opt.barStatusRing: true`. The builder preview draws the same stack.
- **Music page grows out of the visualizer** (`shell.qml`): `musicClicked(cx)` carries the visualizer's middle along the top edge; `island.anchorX` follows it while the media page is open (and returns to the middle while it folds); the box is kept 8 px inside the screen. Top notch / island bars only. Opening the media page any other way still starts from the middle.
- **Not run**: no Qt / Quickshell here. `node tests/*.test.js` pass (new spacing cases in `bar-layout.test.js`).

## Round 5b
- Status stack: each icon is as wide as its symbol and the gap (0.45 barH, 8 px on a rail) is between what is drawn, so the cable, the key and the battery are the same distance apart. Bluetooth is in the stack whenever it is on (quiet until a device connects; hidden only when the bar's Bluetooth setting is Off). The preview used to draw it always.
- A top bar of any kind (also a floating rail pill) now steps aside while a page is open and the media page grows out of the visualizer; before, a rail pill stayed on top of the page and its visualizer dots drew over the track title. Split / bare rails keep their own dashboard behaviour.
