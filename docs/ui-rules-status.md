# UI rules: where each one stands

From a code search on 2026-12-30: "found" means the file shows a sign of the behaviour, not that it was seen on screen.

| Rule | Found in | Still to do |
|---|---|---|
| 2 skeleton | Launcher, SecurityCenter, FwPage, VersionCommits, StartupWindow, GameCenter, DeviceMenu, MusicCover, MusicLyrics, WallpaperGallery, ImagePicker, WWeather, WGithub, LunaCenter | SecCard, VersionLog, WifiFlyout |
| 2 button progress | SecurityCenter, VersionCenter, GameCenter, DeviceMenu, SetCounterScan | Launcher, WifiFlyout, SetAiModel |
| 3 hold | AppMenu, Lock, LoginGlance, LoginLedger, LoginWords | - |
| 3 undo | NotifCentre, NotesMenu, LunaCenter, ClipMenu, BarBuilder, BarBuilderWindow, DesktopEditor, LoginBuilderWindow, LockPreview, Wardrobe, SetLooks, RicePicker, CommandEditor, SetGestures, SetMouseButtons, Cheatsheet | - |
| 4 stage dim | AppPicker, ActionPick | Settings, WifiQr |
| 4 search expand | ClipMenu, Cheatsheet, Settings, NotesMenu, GameCenter, WallpaperGallery, SwSearch | SecurityCenter, CleanMenu |
| 5 rubber band | AppPicker, AppsView, BgApps, BuilderPanel, BuilderTray, CalPage, CalTab, Calendar, CenterShell, Cheatsheet, ClipMenu, CleanMenu, CmdTree, DesktopEditor, DeviceMenu, ExePicker, GameCenter, ImagePicker, Launcher, LockPreview, LoginMenu, LunaCenter, MusicMenu, NotesMenu, NotifList, QuickChat, QuickTerm, SecurityCenter, SetAiModel, SetLiveWall, SetWallpaper, Settings, StartupWindow, TrayMenu, VersionHero, VersionOptions, WallpaperGallery, WidgetBuilderWindow, WifiFlyout, Slider, VBar | CommandEditor, MusicLyrics, WLyrics, NbSlider, BbSlide, Osd |
| 5 gliding pill | BuilderTabs, CmdCatTabs, SecRail, MusicMenu, GameCenter, Settings, SecurityCenter | DashTab, DashRail, CalTab, DropHeader |
| 5 mask reveal | MusicCover, MediaPage, Dashboard, Settings | Wallpaper, WallpaperGallery |
| 6 icon crossfade | ActionPill, BbToolbar, CleanMenu, ClipMenu, DesktopBuilderWindow, DesktopEditor, DeviceMenu, DropHeader, ExePicker, FocusStreak, FwPage, GameCenter, Launcher, LoginGlance, LunaCenter, MediaPage, MusicTab, NotesMenu, NotifHeader, Panel, PopBtn, SecurityCenter, StartupWindow, WidgetBuilderWindow, WifiIcon | CenterShell, CustomBar, DashStrip, GamePill, NotifIcon, Osd, Overview, SecRail |
| 6 magnetic button | GameCenter, LunaCenter, SecurityCenter, VersionCenter, Calendar | MediaPage |
| 9 rolling digits | Osd, PerfMeter, WMetric | BatteryIcon, FocusStreak |
| 9 drag lift | BarBuilderWindow, Overview | BbPlaced, DesktopEditor, LockPreview, LoginBuilderWindow |
| 9 swipe | NotifRow, NotifCard, ClipMenu, NotesMenu | - |
| 9 checkmark | ClipMenu, GameCenter | VersionCenter, WifiFlyout, DeviceMenu, Launcher, SetAiModel |

## Part 4 notes (opening and focus)

The search counts these as open, but no change is needed:

- `WifiQr.qml` dims the screen with its own scrim.
- `SecurityCenter.qml` and `CleanMenu.qml` have no search field to expand.
- `Settings.qml` dims with the side card's own scrim after a jump to a group.

## Recheck of the "Still to do" column (2026-12-30)

The column above is out of date; a name search misses behaviour that lives in a shared component.

- Patched: CommandEditor wheel rubber band; InkIcon (custom bar icons) and Osd icon crossfade; FocusStreak rolling digits; LoginCustom drag lift; checkmark in SetAiModel and VersionCenter.
- Already done: MediaPage magnetic play (RoundBtn); DashStrip and CenterShell crossfade (DashBtn, HalPillBtn); DashTab and DropHeader pill; widget drag lift (WidgetHost); BbPlaced lift (the dragged copy in BarBuilderWindow); Wallpaper reveal; SetAiModel and Wi-Fi progress; AppMenu / Launcher hold.
- Does not apply: NbSlider (stepper), Osd input, MusicLyrics / WLyrics scrolling (not interactive), DashRail (dashed line), BatteryIcon (no number), BgApps Kill (there is no Kill button), Launcher install progress (runs in a terminal).
- Open: checkmark after a Wi-Fi / Bluetooth connect; BbSlide rubber band; grow-from-source for screenshot, music, clipboard, notes and power menus; game tiles and Settings groups do not expand in place.
- Not rechecked: the other parts' file lists beyond this column.

Update: the Wi-Fi / Bluetooth checkmark, BbSlide rubber band and menu growth listed as open above are now patched (not tested on screen). Settings groups now grow from their row and the game options sheet from its button (game tiles do not expand). Still open: a file-by-file visual check of parts 1, 6, 7, 8 and 9.

## Parts 3 to 9 checked again (2026-12-30)

The gaps found then are closed; see the changelog entry of the same day. The table at the top is from before that pass. `greeter/shell.qml` followed the same day. Not covered: `lumen/`, a separate project.
