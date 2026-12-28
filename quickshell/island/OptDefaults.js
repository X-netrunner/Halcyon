// Every island setting and its default (opt.*). shell.qml keeps the live copy: `property var opt: OD.defaults()`.
// Add a setting here first (with a comment saying what its values are), then give it a row in SettingsRows.js.
// A function, not a constant, so every caller gets its own fresh object.

function defaults() {
    return ({
        launchSpeed: "normal",     // normal | quick | instant : how fast the launcher grows out of the bar (root.launchK)
        launcherPins: [],         // desktop ids pinned in the launcher, in order (right click > Pin, drag to reorder; Ctrl+1..9 opens the first nine)
        launcherIcons: "m",        // s | m | l : the launcher's icon size (the gear)
        launcherRecents: true,    // the Recent row of the launcher's default view (the gear)
        launcherBrowse: true,     // false: the launcher opens as only a search box, like the old Glass search (the gear: Apps on open)
        accentMode: "fixed",       // fixed | cycle : the accent is the wallpaper's main colour, or drifts through all of its colours
        cycleSecs: 30,             // seconds from one wallpaper colour to the next
        termMode: "spectrum",      // spectrum | accent : terminal colours from every wallpaper colour, or from the one accent
        termDrift: false,          // open terminals follow the accent cycle
        wsEnd: "new",              // new | wrap | stay : "next workspace" on the last one (scripts/ws-nav.sh)
        wsStart: "wrap",           // wrap | stay : "previous workspace" on the first one
        wsMax: 9,                  // "next workspace" never opens a workspace above this number
        wpEvery: 0,                // minutes between automatic wallpaper changes (0 = off)
        wpSource: "local",         // local | online | mixed : where "next wallpaper" takes pictures from (scripts/wallpaper.sh)
        wpCat: "nature",           // online category: nature movies anime anime-art space city minimal cars random custom
        wpQuery: "",               // the search word used when wpCat is "custom"
        wpBootNew: false,          // a new random wallpaper at every boot (scripts/wallpaper.sh); off = the one you chose stays
        deskLive: "off",           // off | on : live wallpaper instead of the picture (Wallpaper.qml; Super + Alt + W)
        deskLivePick: "sky",       // which one: "sky" = the Halcyon sky (LiveSky.qml), or a video / GIF path (LiveVideo.qml, scripts/live-wallpapers.sh)
        gamePillSide: "l",         // l | r : the screen edge the game overlay tab is tucked into (GamePill.qml; its Move button flips it)
        deskLiveWord: true,        // the word HALCYON under the mark of the live sky
        widgetHalo: true,          // desktop widgets: the faint dark glow behind the words on a busy wallpaper (WidgetHost.qml)
        widgetReadability: 0,      // desktop widgets: percent added to every widget's own Readability (-30 .. 40)
        widgetDim: "wall",         // off | wall | auto | widgets : dim the whole wallpaper (default) or only behind widgets, so they read (WidgetHost.qml, Wallpaper.qml)
        widgetDimAmt: 0.35,        // how dark (0.1 .. 0.8)
        clockSeconds: false,       // show seconds in the bar clock
        clockDate: true,           // show the weekday and date next to the clock
        calOn: true,               // Calendar master switch (Super + R, >calendar, the clock click, reminders, auto Focus)
        calClock: true,            // a click on the bar clock drops the calendar out of the bar (instead of the old click action)
        calNotify: true,           // reminder notifications
        calFocus: false,           // start a Focus session when a task begins
        calNag: false,             // keep reminding until a task is marked done
        calNagEvery: 5,            // minutes between the nags
        calNagGiveUp: 180,         // stop nagging this many minutes after the task ended
        calTasks: "marked",        // marked | all : which events count as tasks
        clockAlign: "colon",       // colon | text : which part of the clock sits on the screen's centre line (Settings > Clock)
        clockNudge: 0,             // extra px to push the clock right (negative = left), on top of clockAlign
        accentBorder: true,        // the focused window's border takes the wallpaper accent (off = neutral white hairline)
        surface: "tint",           // tint | match | matte | black : the box background (Settings > Look > Box background); matte / black are solid and need the dark theme
        dropDown: "off",           // no longer used: the joined "drag the bar down" island was removed (dropMode in shell.qml is fixed to off)
        osdHold: 1700,             // ms the volume / brightness bar stays
        settingsStyle: "pages",    // tree | pages : the layout of the Settings window (both stay; Settings > Look > Settings layout)
        toastSecs: 0,              // seconds a notification popup stays (0 = what the app asks for)
        critSecs: 30,              // seconds an urgent popup stays before it hides itself (0 = until clicked); it stays in the centre either way
        notifSpot: "edge",         // edge | corner : where the notification centre is opened from: a strip on the right edge, or the top-right corner
        notifQuick: "dnd",         // dnd | airplane : what the round switch in the notification header does (Do not disturb, or Airplane mode: Wi-Fi and Bluetooth off)
        themeAuto: false,          // true: Settings > Look > Theme = Auto: light or dark follows how bright the wallpaper is (setTheme / applyAutoTheme)
        notifStyle: "grouped",     // grouped (supported) | stack, timeline, constellation (obsolete) : the look of the notification centre (Settings > Panels & notifications)
        notifLayout: null,         // the notification box builder's layout (NotifLayout.js); null = the default box
        notifIcon: "symbol",       // symbol | app | pfp : a plain symbol in the accent colour (default), the app's own icon, or your profile picture
        connErrOnly: false,        // Wi-Fi / Bluetooth: false = a notification for every connect / disconnect, true = only when connecting fails (scripts/wifi-connect.sh, bt-set.sh read the flag conn-errors-only)
        wifiVerbose: true,         // Wi-Fi: show every connection step (finding the network, authenticating, obtaining the IP ...) under the list in the utilities box
        bgRefresh: "normal",       // normal | relaxed | slow | auto (High / Medium / Low / Adaptive; its own choice, not part of the Resource use presets) : how often the always-on readers (CPU / battery / network state) look again while nothing needs them fresh (see syncRefresh below)
        viz: "full",               // full | light | off : the music bars in the bar: cava at 30 fps / 15 fps / not started at all
        wsSwipe4: "left",          // left | right : only the starting point for the 4-finger swipes now (Settings > Touchpad gestures sets them; scripts/input-conf.sh reads it once)
        wsInvert: false,           // invert the direction of workspace scrolling: bar wheel over the numbers + 3 / 4 finger swipes (scripts/ws-nav.sh)
        nightTemp: 4000,           // night light colour temperature (K)
        settingsGlass: 0.72,       // how opaque the Settings window is (lower = more see-through)
        lockBg: "solid",           // solid | wallpaper | sky : the plain theme colour, the current wallpaper blurred, or the splash's drifting stars (Lock.qml)
        lockBlur: 40,              // blur radius of that wallpaper (4 .. 64)
        lockTint: 0.55,            // how opaque the theme-colour sheet over the blurred wallpaper is (0 = wallpaper as it is .. 0.95); yours to set
        greeterBg: "lock",         // lock | wallpaper | solid : the login screen (greetd greeter, greeter/shell.qml) copies the lock screen's background, or forces the blurred wallpaper / the plain theme colour
        greeterAvatar: true,       // your picture (ring + ripples) above the name on the login screen
        greeterClock: true,        // clock and date on the login screen
        greeterSeconds: false,     // seconds in that clock
        greeterPower: true,        // Sleep / Restart / Shut down
        greeterSession: true,      // the session name (Tab changes it)
        greeterBattery: false,     // battery level (system data only)
        greeterWifi: false,        // Wi-Fi name (system data only)
        loginGlance: null,         // the Glance layout's options: { style centre|split|minimal, chips chips|icons, power bar|round|off, clock stacked|inline, media, notes, rest 5-120, message } (LoginLayouts.js glance())
        lockGlance: null,          // the same for the lock screen's own layout (only while loginSame is false)
        loginLayout: "classic",    // classic | hearth | ledger | glance | custom : the layout of the login screen (and, with loginSame, of the lock screen). classic = the look from before
        loginSame: true,           // true: the lock screen uses the login screen's layout / parts / look; false: it has its own (lockLayout, lockParts, lockLook)
        loginParts: ({}),          // { clock, date, avatar, session, power, wifi, battery, keyboard, fingerprint } : only the ones you touched (LoginLayouts.js has the rest)
        loginLook: ({}),           // { clockScale 0.6 .. 1.5, dim 0 .. 0.9 (-1 = the layout's own) }
        loginItems: null,          // the layout "custom" (Your own): the pieces you placed (LoginLayouts.js items(); null = the first starter)
        lockItems: null,           // the lock screen's own pieces (only while loginSame is false)
        loginSaved: [],            // your own layouts (Login builder > Layout): snapshots of a layout, LoginLayouts.js saved(); choosing one writes it into loginLayout / loginParts / loginLook / loginItems
        loginTemplate: "",         // the given layout (classic | hearth | ledger | custom = blank) the pieces were loaded from, until you change something
        lockTemplate: "",
        loginActive: "",           // the saved layout in use on the login screen ("" = a ready-made one)
        lockActive: "",            // the same for the lock screen's own layout (only while loginSame is false)
        typePulse: null,           // what leaves the password box when you type: { style soft|beat|glow|ring|off, strength, reach, speed } (LoginLayouts.js pulse())
        lockSky: null,             // the lock screen's stars: { dots, moving, speed, size, shooting, constellation } (LoginLayouts.js sky())
        lockTheme: "system",       // system | dark | light | auto : the white and black of the lock screen (LockPal.qml)
        lockLayout: "classic",     // the lock screen's own layout (only while loginSame is false)
        lockParts: ({}),
        lockLook: ({}),
        utilBtShow: "stars",       // stars | percent : what the Bluetooth tile shows for the connected device
        utilWords: true,           // OFF: the utilities box keeps only the glyphs (the names live in the hover bubbles; Wi-Fi / BT keep their stars)
        lockEngine: "halcyon",     // halcyon | hyprlock : which screen SUPER+L, the idle lock and the power menu's Lock bring up (scripts/lock.sh reads ~/.cache/island/lock-engine). The login at boot is always the Halcyon login manager.
        lockMode: "lock",          // lock | login : after sleep / when locked: the lock screen (widgets allowed) or the login-screen look (no widgets at all)
        loginMode: "keep",         // keep | greeter | lock : what happens at BOOT (Settings > Power & lock > At boot; "Apply" runs scripts/halcyon-greeter.sh apply in a terminal)
        lockWidgets: false,        // OFF by default: the lock screen is just the clock + password. On = battery, Wi-Fi, a notification COUNT and a media card with play / skip buttons
        jelly: false,              // (unslop: off by default) squash and stretch on panels that move or resize (Jelly.qml); off in Gaming mode
        jellyAmt: 1,               // 0.3 .. 2: how much they deform
        splashLock: true,          // the splash on the lock screen that is also the login screen (Lock.qml); needs the master `splash` switch
        splashDim: 0.75,           // 0 .. 0.9 : how dark the screen gets while any splash plays (a black veil under the stars; Splash.qml)
        splashStart: true,         // also play the splash once per login session when the lock screen is NOT the login screen (display-manager users); once per session, never on an island restart
        splashUnlock: true,        // the stars rush out again for ~2 s right after you unlock the screen (SplashPreview.qml, mode "unlock"); needs the login splash switch on; not in Gaming mode or with motion off
        splashShutdown: true,      // shut down / restart from the power menu: the stars are drawn back into the centre first (mode "shutdown"), then the machine goes down
        splashAwayMin: 60,         // minutes: the login and unlock splashes only play after you were away (locked, logged out, off) at least this long; 0 = always
        splashSound: false,        // a quiet chime with the splash (scripts/splash-sound.sh); off by default
        todOn: false,              // time-of-day wallpaper: a soft colour grade over the wallpaper that follows the sun (TimeOfDay.js, Wallpaper.qml); Settings > Splash, sky & time of day
        todStrength: 60,           // 0 .. 100 : how strong that grade is (100 = full dusk orange / deep night blue)
        splash: true,              // the login splash (Splash.qml: moving stars + the Halcyon sparkle) plays on the lock screen when it is also the login screen; Settings > Power & lock
        captureAtCursor: true,     // ON by default. Super + Shift + R (the recording menu) opens at the mouse pointer; off = the top. The screenshot menu has its own corner
        clipAtCursor: true,        // ON by default. Super + V opens the clipboard panel at the mouse pointer (like Windows); off = on the side of the screen
        lockPower: true,           // ON by default. The lock screen's power button (bottom right): Sleep / Restart / Shut down
        lockSwitch: false,         // OFF by default. On = the lock screen has a "Switch user" button (other logged-in users, or a login screen for someone else)
        limMode: "manual",         // manual | auto : Settings > Performance > Limits. auto = the RAM / CPU limits are learned from your own use (startup-view.py adapt-sample, every 5 min)
        resMode: "high",           // low | medium | high : the preset picked in Settings > Performance > Resource use (applyResMode below)
        autoLowBat: false,         // true = switch to the Low resource preset when the charger is unplugged, and back when it is plugged in again (batCheck below)
        preBatMode: "",            // the preset to go back to when the charger returns (set by batCheck; empty = nothing to restore)
        batStrict: false,          // true = Strict battery mode: on battery Low preset + Battery saver profile + No-mercy memory + slow Update speed + music bars off + video wallpaper paused (batStrictCheck below)
        batSaved: ({}),            // what Strict battery mode changed and the values to put back (empty = nothing applied)
        focusQuiet: true,          // true = while a Focus work phase runs, the music bars (cava) stop and a video wallpaper (gslapper) is frozen
        perf: "high",              // low | medium | high : how much the tree view and constellations animate (and how many stars the picture gets)
        fps: 0,                    // frame rate of the tree view and constellations: 0 = every frame of the screen, or 60 / 30 / 20 / 15
        scrollLinger: 3000,        // ms a performance / media page opened by scrolling / swiping the bar stays after the pointer leaves (never shorter than pageClose)
        pageClose: 600,            // ms the performance / media page waits after the pointer leaves the bar before it folds back (150 / 600 / 4000)
        cornerTimeout: 6000,       // ms the bottom-right corner pin / quick utilities overlay remains open
        dndFullscreen: true,       // popups stay quiet while a window is fullscreen (Settings > Notifications); Halcyon's own and urgent ones still show
        treeConst: "full",         // full | corner | off : the constellation behind the tree view (corner = small, tucked into treeConstCorner)
        treeConstCorner: "br",     // tl | tr | bl | br
        treeConstSize: 30,         // % of the tree's width / height the small constellation takes
        treeDots: "load",          // load | even | off : floating dots gather around the heaviest workspaces / windows, spread evenly, or none
        lines: "gpu",              // gpu | cpu : who draws the constellation lines and the tree branches (gpu = plain quads + a small shader, no path tessellation)
        frame: false, frameW: 12, frameR: 22, boxOut: "corner",   // a border around the screen: on/off, thickness (px), inner corner radius (px)
        dashStrip: false,          // the optional stat strip (CPU, memory, GPU, temperature, what is playing) under the dashboard's Calendar page (RailPages.qml, Dashboard.qml)
        barStyle: "island",        // island | notch | custom | off : the floating pill, or a bar hanging from the top edge (NotchBar.qml), or no bar (desktop widgets instead)
        notchTime: true, notchAccent: "theme", notchWs: true, notchWsMin: 5, notchSpecials: true, notchSpecialsSide: "auto", notchViz: true, notchDate: false,   // what the notch shows (Settings > Bar style)
        netRoute: "off", netRouteWifi: false, netRouteSkip: [], netRouteMptcp: false, notchWifi: true, notchBtMode: "connected", notchWifiStyle: "bars", notchSpacing: "compact",
        islWs: true, islWsLook: "numbers", islWsMin: 5, islSpecials: true, islViz: true, islTime: true, islWifi: true, islWifiStyle: "symbol", islBtMode: "on", islBat: true, islBatPct: true, islCaffeine: true,   // what the island shows
        notchBat: true, notchBatPct: false, notchCaffeine: true, notchBg: true,
        deskWidgets: null,         // the desktop widgets { items: [...] } (WidgetData.js; Widget builder + Desktop builder)
        deskStyles: [],            // looks you saved in the Widget builder [{ name, look }]
        deskCoverPause: false,     // true = widgets stop drawing while windows cover the desktop (saves power, but widgets vanish behind transparent windows)
        deskWidgetsOn: true,       // master switch: false = no desktop widgets are drawn and none of their readers run (each widget also has its own Switch off)
        lockDeskWidgets: null,     // the widgets on the LOCK screen { items: [...] }, same format as deskWidgets (Widget builder > Lock screen; placed with the desktop editor; Lock.qml draws them)
        lockDeskWidgetsOn: true,   // false = none of them are drawn on the lock screen
        aiBriefCard: true,         // the daily brief as a notification, once a day, the first time the desktop is used (scripts/halcyon-ai.py brief)
        unusedRemind: true,        // once a month: "N things you barely use" (halcyon-ai.py unused --remind; Startup & processes > Unused)
        aiExplain: true,           // a failed Halcyon service or a new island error gets explained by the local AI (halcyon-ai.py explain ... --if-new)
        deskGrid: true, deskGridSize: 40, deskGridSnap: false, deskCenter: true, deskThirds: false, deskSafe: true, deskMeasure: true,   // the desktop editor's helpers (grid, centre, thirds, safe area, measuring)
        barLayout: null,           // the bar builder's layout { left, center, right } (BarLayout.js); null = the default one
        barSlots: null,            // three layouts you saved yourself in the bar builder
        notchCombo: true, islCombo: true, islSpacing: "compact",   // Wi-Fi + Bluetooth + battery as ONE round icon (StatusRing.qml); off = three separate icons
        bgWhere: "bar",            // corner | bar : where the number of background apps is shown (the box itself always opens bottom-left)
        stars: false,              // constellations in the boxes: off (the default; the Overview keeps its own, treeConst) = none anywhere; the ones below switch single boxes
        starsSettings: true, starsNotifs: true, starsCheatsheet: true, starsCalendar: true, starsPower: true, starsLock: true, starsTerm: true, starsBar: false, barBreathe: true,   // barBreathe = the bar's icons breathe softly while something is going on (Focus running, Caffeine on, charging, background apps, music); starsBar = the moving stars (bar, island, bar builder, wallpaper picker); not tied to `stars`
        dialogStarStyle: "none",   // moving | constellations | both | none : dialog star style (none by default: quiet, clean boxes)
        lazyLoad: true,            // unload closed heavy dialog trees when hidden
        memRuthless: false,        // No-mercy memory freeing: the local model goes 10 s after its last answer, the antivirus analyzer 30 s after its last alert, a closed dialog is freed at once and the idle trim runs every 20 s (Settings > Performance)
        boxShadow: true,           // the soft shadow around every Glass box (Settings > Look; Glass.qml)
        consoleMode: "terminal",   // terminal | chat | music | off : what the console corner opens (Desktop builder > Console). Old "luna" / consoleLuna settings count as chat: Luna is a provider in the chatbox now
        windowMode: "overlay",     // overlay | desktop : centres float above everything, or open as ordinary windows on the workspace (Host.qml)
        floatAll: false,           // every window floats, no tiling (scripts/floating-mode.sh, hyprland/rules.lua)
        uiStyle: "new",            // new | legacy | classic : the quiet redesign, the first calm look, the original (Settings > Look > Interface; Pal.zen / Pal.calm)
        hideHints: true,           // explanations and key hints shrink to a "?" dot that shows them on hover (Settings > Look; Pal.hideHints, Hint.qml)
        recKind: "screen",         // screen | audio : what the recorder (Super + Alt + R) records: the screen, or sound only (Settings > Screen & audio recording)
        recAudio: "system",        // none | system | mic | both : the sound that goes with it (system = what you hear, mic = the default microphone)
        limRam: 600,               // manual RAM limit (MB) for background helper warnings
        limCpu: 10                 // manual CPU limit (%) for background helper warnings
    })
}
