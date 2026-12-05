import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "GlassThemes.js" as GT

// One bar for everything:
//   <text>   search apps (clutter like qv4l2 / avahi / Qt tools is hidden)
//   .        every installed app, A-Z  (".fire" filters that list)
//   >        list of commands (random wallpaper, calculator, settings, power options, ...)
//   =        calculator, e.g.  =2*(3+4)   (Enter copies the result); also unit conversion  =5 km in miles  =72 f to c
//   timer    a countdown that notifies when it ends, e.g.  timer 10m   timer 1h30m tea   timer 25  (minutes)   (Enter starts it)
//   >ask     a quick one-line answer from the local AI, e.g.  >ask how many ml in a cup   (Enter asks, Enter again copies the answer)
//   >do      plain English to a Halcyon action, e.g.  >do move this window to workspace 3   >do gaming mode on   (scripts/halcyon-ai.py)
Item {
    id: root
    property var pal
    property bool active: false
    property string style: "glass"       // spotlight | glass (shell.qml opt.launcherStyle; Settings > Keyboard & launcher > Launcher style)
    // glass = Spotlight's list, but drawn in its own window over a blurred screen (SpotlightHost.qml): at the start there is ONLY the search
    // pill (no list, no hints); the suggestions appear as you type. Its look (Haze) is in GlassThemes.js.
    readonly property bool glass: style === "glass"
    readonly property var th: GT.get()
    // the chosen result (Up / Down, Tab, the mouse); the list below draws it and Enter opens it
    QtObject { id: grid; property int currentIndex: 0 }
    function moveSel(d) {                  // Up / Down in the apps view: a plain list
        var n = results.length
        if (n === 0) return
        grid.currentIndex = Math.max(0, Math.min(n - 1, Math.max(0, grid.currentIndex) + d))
    }
    signal closeRequested()
    signal commandRequested(string cmdId)

    // ---- query history (Up / Down while typing). Newest last; saved in ~/.local/state/island/launcher-history.log
    property var history: []
    property int histIdx: -1            // -1 = what you are typing now, 0 = newest entry, 1 = the one before ...
    property string histDraft: ""
    property bool histBusy: false       // true while history itself is changing the text
    property real hx: -1                // last REAL pointer position, so scrolling under a resting pointer does not move the selection
    property real hy: -1
    function pushHistory(q) {
        q = (q || "").trim()
        if (q === "") return false
        var h = history.filter(function (x) { return x !== q })
        h.push(q)
        if (h.length > 100) h = h.slice(h.length - 100)
        history = h
        return true
    }
    function saveHistory(q) {
        if (pushHistory(q))
            Quickshell.execDetached(["sh", "-c", "mkdir -p ~/.local/state/island && printf '%s\\n' \"$0\" >> ~/.local/state/island/launcher-history.log", q.trim()])
    }
    function histStep(d) {                 // d = +1 older (Up), -1 newer (Down)
        if (history.length === 0) return
        var ni = Math.min(history.length - 1, histIdx + d)
        if (ni < -1 || ni === histIdx) return
        if (histIdx === -1) histDraft = input.text
        histIdx = ni
        histBusy = true
        input.text = ni === -1 ? histDraft : history[history.length - 1 - ni]
        input.cursorPosition = input.text.length
        histBusy = false
    }
    function stepResult(d) {               // Tab / Shift+Tab: next / previous result, wraps around
        var n = results.length
        if (n === 0) return
        grid.currentIndex = (grid.currentIndex + d + n) % n
    }

    property var usage: ({})
    property int serial: 0
    property string query: ""
    property var results: []
    property var cmdResults: []
    property string pendingConfirm: ""
    property bool stagger: false        // staggered entrance only right after opening
    property real speedK: 1             // shell.qml launchK: 1 = Normal, 0.5 = Quick, 0.2 = Instant (Settings > Launcher speed)
    // the whole launcher settles in: it grows a little from 94 % while it fades in (the box around it is already springing open), and
    // folds back a touch quicker. enterP can pass 1 by a hair (the spring), which is the point.
    property real enterP: active ? 1 : 0
    Behavior on enterP {
        NumberAnimation {
            duration: root.active ? Math.max(60, Math.round(560 * root.speedK)) : 160
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.active && root.pal ? root.pal.curveSize : [0.34, 0.8, 0.34, 1, 1, 1]
        }
    }
    transformOrigin: Item.Top
    scale: (root.pal && root.pal.motion > 0.3) ? 0.94 + 0.06 * enterP : 1
    readonly property real decay: 0.97

    // Apps hidden from the normal list and search; they only show up after typing "."
    // (lower-case substrings, matched against the app name and its desktop id). Edit freely.
    readonly property var hiddenPatterns: [
        "avahi", "bssh", "bvnc", "qv4l2", "qvidcap", "lstopo", "hardware locality",
        "xwayland", "qt assistant", "qt designer", "qt linguist", "qdbusviewer", "qdbus",
        "cmake", "jconsole", "jshell", "java policy", "java web", "openjdk", "ibus", "fcitx",
        "uxterm", "xterm", "xfce4-", "nm-connection", "kbuildsycoca", "org.freedesktop",
        "gtk3 icon browser", "gtk-demo", "gtk4 ", "adwaita", "pcmanfm-desktop", "polkit",
        "cups", "system-config-printer", "vim", "electron", "bluetooth adapters", "blueman-adapters",
        "kvantum", "qt5 settings", "qt6 settings", "qt5ct", "qt6ct", "nwg-", "lsp-plugins"
    ]
    // search index per app, built once (cleared when the app list changes): lower-cased name, lower-cased extra text, hidden or not
    property var appIdx: ({})
    function info(a) {
        var k = a.id || a.name
        var x = appIdx[k]
        if (x) return x
        x = { name: (a.name || "").toLowerCase(),
              extra: ((a.genericName || "") + " " + (a.comment || "") + " " + String(a.keywords || "")).toLowerCase(),
              hidden: isHidden(a) }
        appIdx[k] = x
        return x
    }
    // same entries in the same order? then the model is left alone (replacing it rebuilds every delegate)
    property var prevCmds: []
    property var prevApps: []
    property string lastListMode: ""
    function wasShown(list, id) {
        for (var i = 0; i < list.length; i++) if (list[i] && list[i].id === id) return true
        return false
    }
    function sameList(a, b) {
        if (a.length !== b.length) return false
        for (var i = 0; i < a.length; i++) if (a[i] !== b[i]) return false
        return true
    }
    function isHidden(a) {
        if (userHidden[a.id]) return true
        var hay = ((a.name || "") + " " + (a.id || "")).toLowerCase()
        for (var i = 0; i < hiddenPatterns.length; i++)
            if (hay.indexOf(hiddenPatterns[i]) >= 0) return true
        return false
    }

    property string cmdCategory: "all"
    property string runningGame: ""       // the game that runs now (shell.qml): "Stop the game" is only listed then
    property bool firewallInstalled: false // ai-firewall is installed (shell.qml): its two commands are only listed then
    property bool antivirusInstalled: false // ai-antivirus is installed (shell.qml): the Security category and its exceptions are only listed then
    readonly property bool securityOn: firewallInstalled || antivirusInstalled
    property int infoIdx: -1              // the command row whose description popup is open (-1 = none)

    // ---- app menu: right-click, the "..." button, Ctrl+K or Alt+Enter on an app. Uninstall, debug run, logs, reset settings, hide ...
    // (scripts/app-manager.py decides which rows fit the app: a package, a flatpak, an AppImage ...)
    readonly property string amScript: Quickshell.env("HOME") + "/.config/Halcyon/scripts/app-manager.py"
    property int menuFor: -1               // the result row whose menu is open (-1 = none)
    property string menuApp: ""            // its desktop id
    property string menuSrc: ""            // pacman | aur | flatpak | local | unknown
    property string menuPkg: ""
    property bool menuRunning: false
    property var menuActs: []              // the rows app-manager.py sent: { id, label, desc, danger, confirm }
    property bool menuLoading: false
    property int menuSel: 0
    property string menuArm: ""            // a row that ends something (Force quit): Enter again does it
    readonly property bool menuOpen: menuFor >= 0
    readonly property var menuRows: [{ id: "__open", label: "Open", desc: "", danger: false, confirm: false }].concat(menuActs)
    property var userHidden: ({})          // apps you hid from the launcher (~/.config/Halcyon/launcher-hidden.txt); still listed after "."
    function srcLabel(src, pkg) {
        return src === "pacman" ? "Arch package  " + pkg : src === "aur" ? "AUR package  " + pkg : src === "flatpak" ? "Flatpak  " + pkg
             : src === "local" ? "Added by hand (a launcher entry in your home folder)" : "Not from a package"
    }
    function openMenu(i) {
        var e = results[i]
        if (!e || !gridMode) return
        grid.currentIndex = i
        menuProc.running = false
        menuFor = i; menuApp = e.id || ""; menuActs = []; menuSrc = ""; menuPkg = ""; menuRunning = false
        menuSel = 0; menuArm = ""; menuLoading = true
        menuProc.command = ["python3", amScript, "actions", menuApp]
        menuProc.running = true
    }
    function closeMenu() {
        menuProc.running = false
        menuFor = -1; menuActs = []; menuArm = ""; menuLoading = false
    }
    function menuRun(i) {
        var a = menuRows[i]
        if (!a) return
        if (a.id === "__open") { var n = menuFor; closeMenu(); launch(n); return }
        if (a.confirm && menuArm !== a.id) { menuArm = a.id; return }
        var app = menuApp
        Quickshell.execDetached(["python3", amScript, "do", a.id, app])
        if (a.id === "hide" || a.id === "unhide") {          // stay in the bar: the list changes under your eyes
            var h = Object.assign({}, userHidden)
            if (a.id === "hide") h[app] = true; else delete h[app]
            userHidden = h
            appIdx = ({})
            closeMenu()
            refresh()
            return
        }
        closeMenu()
        closeRequested()                                     // the terminal (or the app) takes over
    }
    Process {
        id: menuProc
        stdout: StdioCollector {
            onStreamFinished: {
                var d = null
                try { d = JSON.parse(text) } catch (e) { d = null }
                if (root.menuFor < 0) return
                root.menuLoading = false
                if (!d || d.id !== root.menuApp) return
                root.menuActs = d.actions || []
                root.menuSrc = d.source || ""
                root.menuPkg = d.pkg || ""
                root.menuRunning = d.running === true
                root.menuSel = 0
            }
        }
    }
    function loadHidden() { hiddenProc.running = false; hiddenProc.running = true }
    Process {
        id: hiddenProc
        command: ["sh", "-c", "cat ~/.config/Halcyon/launcher-hidden.txt 2>/dev/null; true"]
        stdout: StdioCollector {
            onStreamFinished: {
                var h = {}, n = 0
                text.split("\n").forEach(function (l) { l = l.trim(); if (l) { h[l] = true; n++ } })
                var same = n === Object.keys(root.userHidden).length
                if (same) for (var k in h) if (!root.userHidden[k]) { same = false; break }
                if (same) return
                root.userHidden = h
                root.appIdx = ({})
                refreshT.restart()
            }
        }
    }

    // ---- install: "+name" searches the repos, the AUR and Flathub (app-manager.py search); Enter installs it in a terminal
    readonly property string instArg: mode === "install" ? q0.substring(1).trim() : ""
    property var instResults: []
    property bool instBusy: false
    property string instFor: ""            // the text instResults belong to
    property int instSel: 0
    onInstArgChanged: {
        instResults = []; instSel = 0
        if (instArg.length >= 2) instT.restart()
        else { instT.stop(); instProc.running = false; instBusy = false; instFor = "" }
    }
    Timer {
        id: instT
        interval: 450
        onTriggered: {
            instProc.running = false
            instFor = root.instArg
            instBusy = true
            instProc.command = ["python3", root.amScript, "search", root.instArg]
            instProc.running = true
        }
    }
    Process {
        id: instProc
        stdout: StdioCollector {
            onStreamFinished: {
                var d = []
                try { d = JSON.parse(text) } catch (e) { d = [] }
                if (root.instFor !== root.instArg) return
                root.instBusy = false
                root.instResults = d
                root.instSel = 0
            }
        }
    }
    function installRow(i) {
        var r = instResults[i]
        if (!r || r.installed) return
        saveHistory(query)
        Quickshell.execDetached(["python3", amScript, "install", r.source, r.id])
        closeRequested()
    }
    function stepInst(d) {
        var n = instResults.length
        if (n > 0) instSel = (instSel + d + n) % n
    }
    // the order of the command list: groups first, then this order inside each group (anything not listed goes last)
    readonly property var catOrder: ["system", "security", "desktop", "tools", "games", "power"]
    readonly property var cmdOrder: [
        "builder", "grp:modes",
        "settings", "display", "printer", "wifi", "bluetooth", "startupview", "quickterm", "cheatsheet", "reload", "versions", "tour",
        "desktopedit", "bartoggle", "wallgallery", "wardrobe", "weeklysky", "focusgraph", "wallpaper", "theme", "barstyle", "edgemode", "routing",
        "calendar", "notes", "notesall", "study", "luna", "clipboard", "screenshot", "capture", "music", "music-doctor", "lyrics", "queue", "ask", "do", "install", "calc", "tool-colorpick", "tool-measure", "tool-wifi-qr", "multidl", "tool-updates-now", "tool-updates-run", "tool-snippets", "tool-windows", "tool-mixer", "tool-zoom", "tool-vpn", "record", "extradim", "caffeine", "dnd", "notifications", "apps",
        "security", "firewall", "firewall-dashboard", "exceptions",
        "gamecenter", "games", "games-stop",
        "power", "gaming", "cool", "profile-auto", "profile-power-saver", "profile-balanced", "profile-performance", "lock", "suspend", "logout", "reboot", "shutdown"
    ]
    // ">"  = adaptive: your most used commands first (usage.log, "cmd:<id>", decayed like the apps), topped up from cmdCore while
    //        you have used fewer than cmdShort; ">." = every command, grouped by category. Words or a category chip search them all.
    readonly property bool cmdAll: mode === "cmd" && q0.substring(1).trim() === "."
    readonly property bool cmdGrouped: mode === "cmd" && cmdAll && cmdCategory === "all"
    readonly property var groupKeys: ["music", "tools", "toggles", "modes"]
    readonly property int cmdShort: 10
    readonly property var cmdCore: ["settings", "security", "wallgallery", "builder", "calendar", "notes", "clipboard", "screenshot", "capture",
        "ask", "calc", "cheatsheet", "startupview", "reload", "gamecenter", "games-stop", "power", "grp:modes"]
    property int cmdTucked: 0
    function cmdRank(c) {
        var ci = catOrder.indexOf(c.cat), oi = cmdOrder.indexOf(c.id)
        return (ci < 0 ? 9 : ci) * 1000 + (oi < 0 ? 999 : oi)
    }

    // ---- commands (">" mode). confirm = needs Enter twice.
    readonly property var commands: [
        // ---- group rows: a few commands folded into one row. Enter on it opens the bar on that group (">builders ", like ">game ");
        // inside, the group's own commands are listed. The members are not in the short list or in ">." any more, but a word still finds them.
        { id: "builder", name: "Builders", desc: "Bar, Desktop, Widgets and Notifications: one window with a tab for each", glyph: 0xF0208, kw: "builder builders layout bar widgets desktop notification lock screen", cat: "desktop" },
        { id: "grp:modes", group: "modes", name: "Power modes", desc: "Gaming, Cool, Caffeine and the Auto / Battery saver / Balanced / Performance profiles", glyph: 0xF0079, kw: "power mode profile gaming cool caffeine battery performance", cat: "power" },
        { id: "wallgallery", name: "Wallpaper gallery", desc: "Interactive 3D carousel & search gallery (Tide style)", glyph: 0xF024B, kw: "wallpapers gallery background images picker choose coverflow", cat: "desktop" },
        { id: "splash", name: "Play the splash", desc: "The login animation: moving stars and the Halcyon sparkle (click or any key skips it)", glyph: 0xF035B, kw: "splash logo intro boot login animation stars sparkle startup screen", cat: "system", hide: true },
        { id: "wardrobe", name: "Wardrobe", desc: "Your saved looks as cards: wallpaper, widgets, colours, bar and effects. Save how it looks now, or wear another look with a doors animation", glyph: 0xF0A4B, kw: "wardrobe looks themes outfit save wallpaper widgets colours style switch change preset appearance", cat: "desktop" },
        { id: "weeklysky", name: "Weekly sky", desc: "Your week as stars: one for every focus session, finished task and calendar event. Save it as a picture to share", glyph: 0xF04CE, kw: "weekly sky week stars constellation focus tasks calendar wrapped share picture summary", cat: "desktop", hide: true },
        { id: "focusgraph", name: "Focus streak graph", desc: "Your streak with its flame, today's minutes against the goal, the last 14 days, 12 weeks and your milestones, with Start / Pause / Stop for a Focus session (Space). Also `halcyon focus-graph`, or click the Focus streak graph widget", glyph: 0xF051B, kw: "focus streak graph days best minutes pomodoro history stats", cat: "desktop", hide: true },
        { id: "startupview", name: "Startup & processes", desc: "Everything that starts with the desktop and what is running: RAM, CPU, switches, End", glyph: 0xF035B, kw: "startup autostart boot login processes running ram memory cpu htop task manager services apps kill end", cat: "system" },
        { id: "calendar", name: "Calendar", desc: "Google Calendar: your events by day, with reminder notifications", glyph: 0xF00ED, kw: "calender calendar agenda schedule tasks events google reminders meeting", cat: "tools" },
        { id: "notes", name: "New note", desc: "A small panel on the side of the screen: type a note and press Enter to save it (Super + N)", glyph: 0xF03EB, kw: "notes note new write memo text scratchpad todo tasks quick add", cat: "tools" },
        { id: "notesall", name: "All notes", desc: "Every note in one window: search, filter, pin, tick off, copy and delete", glyph: 0xF03EB, kw: "notes all view list browse read search saved memo scratchpad todo tasks pinned", cat: "tools", hide: true },
        { id: "clipboard", name: "Clipboard history", desc: "What you copied lately: search, click or Enter to copy it back, delete one or clear all. Copies from password managers are not kept", glyph: 0xF014C, kw: "clipboard history copy paste copied clip cliphist recent wl-copy", cat: "tools" },
        { id: "screenshot", name: "Screenshot", desc: "A small menu: Region, Window or Full screen, then Copy, Save, Both or Text (Super + Shift + S)", glyph: 0xF0100, kw: "screenshot screen capture grim slurp region window full print snip snap", cat: "tools" },
        { id: "capture", name: "Record menu", desc: "Record a region, a window or the whole screen, or just audio, and pick the sound that goes with it (Super + Shift + R)", glyph: 0xF0EC2, kw: "capture record recording screen region video rec audio sound mic menu", cat: "tools" },
        { id: "music", name: "Halcyon Music", desc: "Open Halcyon Music (Super + M)", glyph: 0xF075A, kw: "music halcyon halcyon-music spotify player song audio songs", cat: "tools", grp: "music", hide: true },
        { id: "music-doctor", name: "Music doctor", desc: "Run halcyon-musicd --doctor to check daemon status, token validity, cache integrity, and Spotify endpoint probes", glyph: 0xF0128, kw: "music doctor halcyon-music halcyon-musicd spotify test diagnostic probes cache check", cat: "tools", grp: "music" },
        { id: "lyrics", name: "Lyrics", desc: "The lyrics of the song that plays, in a panel on the side. Works with any player that shows up in the bar (Spotify app, browser, mpv ...): from a .lrc file next to the song, lrclib.net or lyrics.ovh, and spotify_player if you have it. Also the Lyrics chip on the music page", glyph: 0xF0387, kw: "lyrics song words music spotify sing text genius spotify_player", cat: "tools", grp: "music" },
        { id: "queue", name: "Music queue", desc: "What plays next on your Spotify account (needs spotify_player). Read-only: it shows the queue, it does not change it. Also the Queue chip on the music page", glyph: 0xF0CB9, kw: "queue next up music spotify playlist upcoming songs spotify_player", cat: "tools", grp: "music" },
        { id: "record", name: "Screen recorder", desc: "On-demand screen or audio recording, with desktop sound and / or microphone, to ~/Videos/Recordings (Super + Alt + R starts and stops it at once, Super + Shift + R opens the menu)", glyph: 0xF012F, kw: "record screen capture video stream cast obs", cat: "tools", hide: true },
        { id: "tool-colorpick", name: "Color picker", desc: "Click any pixel on the screen: its colour is copied (#rrggbb) and shown as a swatch (Super + Shift + C)", glyph: 0xF0A75, kw: "color colour picker eyedropper pixel hex rgb hsl design css", cat: "tools", grp: "tools" },
        { id: "tool-measure", name: "Measure on screen", desc: "Drag a box: its size in pixels is copied (Super + Alt + M)", glyph: 0xF0A60, kw: "measure ruler size pixels width height dimensions screen", cat: "tools", grp: "tools" },
        { id: "tool-wifi-qr", name: "Wi-Fi QR code", desc: "A QR code of the Wi-Fi you are on: a friend scans it with the phone camera and joins, no password to read out", glyph: 0xF0432, kw: "wifi wi-fi qr code share password network guest join", cat: "tools", grp: "tools" },
        { id: "multidl", name: "Download the copied link over all networks", desc: "Copy a download link, run this: the file is fetched in pieces over Ethernet and Wi-Fi at the same time (a normal download uses one). Needs a server that allows ranges; otherwise it is a normal download", glyph: 0xF01DA, kw: "download dl faster speed two links ethernet wifi multi split aria2 axel copy link url file", cat: "tools", grp: "tools" },
        { id: "tool-updates-now", name: "Check for updates", desc: "Count the waiting pacman and AUR updates now (needs pacman-contrib). For a daily check: halcyon updates timer on", glyph: 0xF06B0, kw: "updates upgrade pacman aur yay packages outdated system", cat: "tools", grp: "tools" },
        { id: "tool-updates-run", name: "Run system updates", desc: "Open a terminal and run the update (yay or pacman -Syu)", glyph: 0xF06B0, kw: "updates upgrade pacman aur yay packages install system", cat: "tools", grp: "tools" },
        { id: "tool-snippets", name: "Paste a snippet", desc: "Pick a saved text (address, signature, reply ...) and it is typed into the window you were in. Add one with: halcyon snippets add <name> <text>", glyph: 0xF0E15, kw: "snippet snippets text expander template paste type canned reply signature", cat: "tools", grp: "tools" },
        { id: "tool-windows", name: "Switch window", desc: "A list of every open window, most recently used first (Alt + Shift + Tab). Alt + Tab flips to the previous one", glyph: 0xF05AC, kw: "window windows switch alt tab app focus list", cat: "tools", grp: "tools" },
        { id: "tool-mixer", name: "Volume per app", desc: "Choose an app that plays sound and set its own volume, or mute it. In a terminal: halcyon mixer set spotify 30", glyph: 0xF057E, kw: "volume mixer app per application spotify discord sound audio mute", cat: "tools", grp: "tools" },
        { id: "tool-zoom", name: "Magnifier", desc: "Zoom the whole screen in and out (Super + Alt + Z toggles 2x); good for small text and for checking pixels", glyph: 0xF0349, kw: "zoom magnifier magnify screen enlarge accessibility lens", cat: "tools", grp: "tools" },
        { id: "tool-vpn", name: "VPN on / off", desc: "Switch your VPN (NetworkManager, WireGuard or Tailscale) on or off; with several it asks which", glyph: 0xF0582, kw: "vpn wireguard tailscale network tunnel privacy openvpn", cat: "tools", grp: "tools" },
        { id: "firewall", name: "Firewall", desc: "Opens the Security center on its Firewall page: a live graph, bans, rules and profiles, blocklist feeds, history, and the network doctor", glyph: 0xF0565, kw: "firewall ai-firewall ufw security network ports blocked banned bans attack scan protect shield", cat: "security", hide: true },
        { id: "firewall-dashboard", name: "Firewall dashboard", desc: "The live firewall dashboard in a terminal: counters, a drops graph, bans and detections; press a to ask it what's wrong", glyph: 0xF0128, kw: "firewall dashboard ai-firewall top monitor network traffic bans ask doctor", cat: "security", hide: true },
        { id: "tour", name: "Guided tour", desc: "Replay the walkthrough of the island, its panels and shortcuts", glyph: 0xF02D6, kw: "tutorial help intro welcome walkthrough onboarding whats new release notes learn", cat: "system" },
        { id: "desktopedit", name: "Place widgets on the desktop", desc: "Drag, resize and add your widgets right on the screen", glyph: 0xF0208, kw: "widgets desktop move drag place resize edit layout", cat: "desktop", hide: true },
        { id: "bartoggle", name: "Top bar on / off", desc: "Switch the top bar off (use desktop widgets instead) or back on", glyph: 0xF0208, kw: "bar top off hide disable remove widgets", cat: "desktop", hide: true },
        { id: "reload", name: "Reload", desc: "Reload Hyprland, the terminal colours and the island", glyph: 0xF0450, kw: "restart refresh apply config hyprland island quickshell", cat: "system" },
        { id: "wallpaper", name: "Random wallpaper", desc: "Switch to a new wallpaper now", glyph: 0xF02E9, kw: "background change image", cat: "desktop" },
        { id: "ask", name: "Ask the AI", desc: "Type >ask and a question for a quick answer from your local model. Ask how to change something in Halcyon (\"how do I turn off the constellations\") and you get the steps; Enter then takes you to that setting", glyph: 0xF0B79, kw: "ai ask question answer llm ollama chat quick help how guide setting where turn off", cat: "tools" },
        { id: "do", name: "Do it in plain English", desc: "Type >do and what you want: \"move this window to workspace 3\", \"gaming mode on\", \"volume 40\". Clear phrases work without the AI", glyph: 0xF06A9, kw: "ai do command action natural language plain english voice", cat: "tools" },
        { id: "install", name: "Install apps", desc: "Search the repos, the AUR and Flathub and install in a terminal. Same as typing  +name  in the bar. Right-click any app (or Ctrl+K) to uninstall, debug or reset it", glyph: 0xF01DA, kw: "install add get software store package pacman aur flatpak flathub uninstall remove debug app manager", cat: "tools" },
        { id: "calc", name: "Calculator", desc: "Type = then an expression or a conversion (=5 km in miles); \"timer 10m\" starts a countdown", glyph: 0xF00EB, kw: "math calculate convert units timer countdown", cat: "tools" },
        { id: "theme", name: "Light / dark theme", desc: "Switch the whole desktop between the dark and the light theme (toggle)", glyph: 0xF0594, kw: "dark light mode appearance colours day night", cat: "desktop" },
        { id: "settings", name: "Settings", desc: "Theme, wallpaper, scrolling, default apps, transparency, motion, gaming", glyph: 0xF0493, kw: "rice options look theme gear config", cat: "system" },
        { id: "extradim", name: "Extra dim display", desc: "Dim screen backlight to minimum (Super + Alt + D)", glyph: 0xF058F, kw: "dim brightness backlight dark night minimum screen", cat: "tools", grp: "tools" },
        { id: "versions", name: "Version Center", desc: "Update Halcyon, LUNA, Halcyon Music, Halcyon Files, ai-antivirus and ai-firewall, or install an older version of any of them by picking a commit. Pin, roll back, and see what changed first", glyph: 0xF06B0, kw: "versions version update updates upgrade downgrade rollback roll back pin commit install old halcyon luna music halcyon-music files file manager halcyon-fm fm ai-antivirus ai-firewall antivirus firewall", cat: "system" },
        { id: "security", name: "Security Center", desc: "", glyph: 0xF0565, kw: "security firewall antivirus ai-antivirus virus malware scan ban bans shield protect", cat: "security" },
        { id: "exceptions", name: "Antivirus exceptions", desc: "", glyph: 0xF0780, kw: "exceptions exclusions exclude allow allowlist whitelist ignore trusted antivirus claude agy", cat: "security", hide: true },
        { id: "luna", name: "Luna", desc: "Chat with Luna, the local assistant. Every chat is saved: open an old one and carry on where it stopped", glyph: 0xF0594, kw: "luna assistant chat ai talk conversation sessions history agent", cat: "tools" },
        { id: "study", name: "Study Center", desc: "Add PDFs, slides, notes or photos of pages and ask questions about them; the answers name the page. Also a revision summary, a quiz and flashcards. All on this computer", glyph: 0xF0474, kw: "study learn pdf notes lecture slides exam revise revision quiz flashcards summary ask questions document book homework", cat: "tools" },
        { id: "gamecenter", name: "Game Center", desc: "Your games with cover art: add a Windows game (.exe), read Steam, Epic and GOG, Proton versions and the system check for games", glyph: 0xF0297, kw: "game games center library add exe import steam epic gog stores proton runtimes doctor check settings launcher", cat: "games" },
        { id: "games", name: "Games", desc: "Your game library: Enter launches. Type  >  and its name (or  >game  for the list) to find one (Steam games and the .exe games you added). Halcyon rests while a game runs", glyph: 0xF0297, kw: "game games play library steam proton launcher", cat: "games" },
        // only listed while a game runs (runningGame)
        { id: "games-stop", name: "Stop the game", desc: "Stop the running game completely (no leftover wine processes); Halcyon goes back to normal", glyph: 0xF04DB, kw: "game stop quit kill close running", cat: "games" },
        { id: "power", name: "Power options", desc: "Lock, sleep, log out, restart, shut down", glyph: 0xF0425, kw: "session", cat: "power" },
        { id: "gaming", name: "Gaming mode", desc: "Performance profile, effects off, helpers stopped (toggle)", glyph: 0xF0297, kw: "game fast performance snappy", cat: "power", grp: "modes" },
        { id: "cool", name: "Cool mode", desc: "Turbo off and the CPU capped at 70 % so the computer runs cooler and quieter (toggle)", glyph: 0xF0717, kw: "cool temperature heat hot fan quiet thermal cpu", cat: "power", grp: "modes" },
        { id: "caffeine", name: "Caffeine (keep screen awake)", desc: "No dimming, idle lock or idle sleep until you turn it off (toggle)", glyph: 0xF0176, kw: "coffee awake sleep idle lock inhibit stay on", cat: "tools", grp: "modes" },
        { id: "apps", name: "Background apps", desc: "Spotify, Discord ... running without a window: open or quit them", glyph: 0xF003B, kw: "running tray spotify discord quit close processes", cat: "tools", hide: true },
        { id: "routing", name: "App routing on / off", desc: "Send Spotify to the music workspace and Discord to communication when they open (toggle)", glyph: 0xF0A2D, kw: "spotify discord music communication workspace automatic move", cat: "desktop", grp: "toggles" },
        { id: "cheatsheet", name: "Shortcuts (cheatsheet)", desc: "Tree of every shortcut and gesture; change them or add your own", glyph: 0xF030C, kw: "keybinds keys shortcuts bindings gestures help", cat: "system" },
        { id: "notifications", name: "Notifications", desc: "Open the notification centre", glyph: 0xF009A, kw: "notifs inbox bell history", cat: "tools" },
        { id: "quickterm", name: "Quick terminal", desc: "Pop-out terminal for one-shot commands and sysmode", glyph: 0xF0489, kw: "terminal shell command console sysmode run", cat: "system", hide: true },
        { id: "edgemode", name: "Edge boxes: hover / click", desc: "Open notifications, console and utilities by hovering the edge, or by clicking it", glyph: 0xF0A2D, kw: "edge hover click corner notifications console utilities toggle", cat: "desktop", grp: "toggles" },
        { id: "dnd", name: "Toggle do not disturb", desc: "Silence popups, keep storing notifications", glyph: 0xF009B, kw: "notifications mute quiet focus", cat: "tools", grp: "toggles" },
        { id: "barstyle", name: "Switch bar style", desc: "Island (floating pill) or Notch (hangs from the top edge)", glyph: 0xF0208, kw: "bar style notch island", cat: "desktop", hide: true },
        { id: "display", name: "Display & Projector Manager", desc: "Mirror screen to projector, extend right/left, or external-only (Super + P)", glyph: 0xF021F, kw: "monitor display screen projector mirror clone extend dual second presentation", cat: "system" },
        { id: "printer", name: "Printer Manager", desc: "Manage printers, print queue, and CUPS settings", glyph: 0xF042A, kw: "printer print cups documents hardware add queue", cat: "system" },
        { id: "profile-auto", name: "Power mode: Auto", desc: "Let the power manager decide (load, battery, heat)", glyph: 0xF0079, kw: "battery profile", cat: "power", grp: "modes" },
        { id: "profile-power-saver", name: "Power mode: Battery saver", desc: "", glyph: 0xF0079, kw: "battery profile", cat: "power", grp: "modes" },
        { id: "profile-balanced", name: "Power mode: Balanced", desc: "", glyph: 0xF0079, kw: "battery profile", cat: "power", grp: "modes" },
        { id: "profile-performance", name: "Power mode: Performance", desc: "", glyph: 0xF04C5, kw: "battery profile speed", cat: "power", grp: "modes" },
        { id: "wifi", name: "Toggle Wi-Fi", desc: "", glyph: 0xF0928, kw: "network wireless", cat: "system", grp: "toggles" },
        { id: "bluetooth", name: "Toggle Bluetooth", desc: "", glyph: 0xF00AF, kw: "bt", cat: "system", grp: "toggles" },
        { id: "lock", name: "Lock screen", desc: "", glyph: 0xF033E, kw: "", cat: "power", hide: true },
        { id: "suspend", name: "Sleep", desc: "", glyph: 0xF04B2, kw: "suspend", cat: "power", hide: true },
        { id: "logout", name: "Log out", desc: "", glyph: 0xF0343, kw: "exit", confirm: true, cat: "power", hide: true },
        { id: "reboot", name: "Restart", desc: "", glyph: 0xF0709, kw: "reboot", confirm: true, cat: "power", hide: true },
        { id: "shutdown", name: "Shut down", desc: "", glyph: 0xF0425, kw: "poweroff", confirm: true, cat: "power", hide: true }
    ]

    // ---- mode
    readonly property string q0: query.replace(/^\s+/, "")
    onQ0Changed: favSel = ""
    readonly property string mode: /^>\s*ask\s/i.test(q0) ? "ask" : (/^>\s*do\s/i.test(q0) ? "do" : modeBase)
    readonly property bool aiMode: mode === "ask" || mode === "do"
    readonly property string modeBase: q0.charAt(0) === ">" ? "cmd"
                                 : q0.charAt(0) === "+" ? "install"
                                 : ((q0.charAt(0) === "=" || /^timer\s/i.test(q0)) ? "calc"
                                 : (q0.charAt(0) === "." ? "all" : "apps"))
    readonly property bool gridMode: mode === "apps" || mode === "all"
    readonly property var calcOut: evalCalc(q0.charAt(0) === "=" ? q0.substring(1) : q0)

    // ---- size the bar should grow to (the island follows these)
    readonly property real wantedWidth: glass ? th.width : (gridMode ? 580 : 540)
    readonly property int searchH: glass ? th.pillH : (pal.zen ? 52 : 46)
    readonly property int footH: pal.zen && mode === "cmd" ? 22 : 16          // the new style puts the command groups down there
    // Glass search: its card is the content + 2 * th.pad (it was + 44 when the pad was 22), so the modes below that are not the plain
    // search line keep the same inner height they always had
    readonly property real glassTrim: glass ? 44 - 2 * th.pad : 0
    readonly property real wantedHeight: {
        // margins 36 + search + header 14 + footer + 4 gaps of 12 = base + content
        var base = 36 + searchH + 14 + footH + 48
        if (mode === "calc") return 36 + searchH + 12 + 64 - glassTrim
        if (menuOpen) return 36 + searchH + 12 + 48 + Math.min(9, menuRows.length) * 38 + 12 - glassTrim
        if (mode === "install") return 36 + searchH + 12 + (instResults.length === 0 ? 56 : Math.min(6, instResults.length) * 52 + 4) + 8 - glassTrim
        if (aiMode) return 36 + searchH + 12 + Math.max(64, aiBox.implicitHeight) + 12 + 16 - glassTrim
        if (mode === "cmd") return base + Math.max(1, Math.min(7, cmdResults.length)) * 46 + (infoIdx >= 0 && cmdResults[infoIdx] ? infoBox.height + 12 : 0) - glassTrim
        // glass: the card is the padding (th.pad) on both sides + the search pill, and nothing under it until something is typed
        if (glass && gridMode) return 2 * th.pad + searchH + (query.trim() === "" ? 0 : 12 + (results.length === 0 ? 40 : Math.min(6, results.length) * (th.rowH + th.rowGap) + 4))
        return base + (results.length === 0 ? 40 : Math.min(6, results.length) * 52 + 4)
    }

    // the command groups (All / Desktop / System ...): beside "Commands" in the earlier styles, under the list in the new one
    // (nothing button-like sits above the results there)
    component CatTabs: Row {
        spacing: 4
        Repeater {
            model: [
                { id: "all", label: "All" },
                { id: "desktop", label: "Desktop" },
                { id: "system", label: "System" },
                { id: "security", label: "Security" },
                { id: "tools", label: "Tools" },
                { id: "games", label: "Games" },
                { id: "power", label: "Power" }
            ]
            delegate: Rectangle {
                required property var modelData
                readonly property bool activeCat: root.cmdCategory === modelData.id
                visible: modelData.id !== "security" || root.securityOn
                height: root.pal.zen ? 22 : 20
                width: catText.implicitWidth + (root.pal.zen ? 20 : 16)
                radius: height / 2
                color: activeCat ? (root.pal.zen ? root.pal.chosenFill : Qt.alpha(root.pal.accent, 0.20)) : (catMa.containsMouse ? Qt.alpha(root.pal.text, 0.08) : Qt.alpha(root.pal.text, root.pal.zen ? 0.04 : 0.03))
                border.width: root.pal.bw
                border.color: activeCat ? Qt.alpha(root.pal.accent, 0.45) : Qt.alpha(root.pal.lineSoft, 0.4)
                Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                Behavior on border.color { ColorAnimation { duration: 120; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }

                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    id: catText
                    anchors.centerIn: parent
                    text: modelData.label
                    font.family: root.pal.uiFont
                    font.pixelSize: root.pal.zen ? 11 : 10
                    font.weight: activeCat ? Font.Medium : Font.Normal
                    color: activeCat ? (root.pal.zen ? root.pal.chosenText : root.pal.accent) : (catMa.containsMouse ? root.pal.text : root.pal.muted)
                    Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                }

                MouseArea {
                    id: catMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.cmdCategory = modelData.id
                        root.refresh()
                    }
                }
            }
        }
    }

    // ---- usage ranking (decayed launch count, log in ~/.local/state/island/usage.log)
    property bool dirty: true           // the result list is out of date (usage changed); rebuilt on the next open
    function bumpScore(id) {
        dirty = true
        serial++
        var u = usage[id]
        usage[id] = { s: (u ? u.s * Math.pow(decay, serial - u.n) : 0) + 1, n: serial }
    }
    function score(id) {
        var u = usage[id]
        return u ? u.s * Math.pow(decay, serial - u.n) : 0
    }
    function fuzzy(q, s) {
        var j = 0
        for (var i = 0; i < s.length && j < q.length; i++) if (s[i] === q[j]) j++
        return j === q.length
    }

    // ---- unit conversion and timers (calc mode). Offline: no rates, nothing downloaded.
    readonly property var unitGroups: ({
        len:   { m: 1, meter: 1, meters: 1, km: 1000, kilometer: 1000, kilometers: 1000, cm: 0.01, mm: 0.001, mi: 1609.344, mile: 1609.344, miles: 1609.344,
                 ft: 0.3048, foot: 0.3048, feet: 0.3048, "in": 0.0254, inch: 0.0254, inches: 0.0254, yd: 0.9144, yard: 0.9144, yards: 0.9144 },
        mass:  { kg: 1, g: 0.001, mg: 0.000001, lb: 0.45359237, lbs: 0.45359237, pound: 0.45359237, pounds: 0.45359237, oz: 0.028349523125, ounce: 0.028349523125, ounces: 0.028349523125 },
        vol:   { l: 1, liter: 1, liters: 1, litre: 1, litres: 1, ml: 0.001, gal: 3.785411784, gallon: 3.785411784, gallons: 3.785411784, cup: 0.2365882365, cups: 0.2365882365,
                 floz: 0.0295735295625, tbsp: 0.01478676478125, tsp: 0.00492892159375 },
        speed: { "m/s": 1, ms: 1, "km/h": 0.2777777778, kmh: 0.2777777778, kph: 0.2777777778, mph: 0.44704, knot: 0.5144444444, knots: 0.5144444444 },
        data:  { b: 1, kb: 1000, mb: 1000000, gb: 1000000000, tb: 1000000000000, kib: 1024, mib: 1048576, gib: 1073741824, tib: 1099511627776 },
        time:  { s: 1, sec: 1, secs: 1, min: 60, mins: 60, minute: 60, minutes: 60, h: 3600, hr: 3600, hrs: 3600, hour: 3600, hours: 3600, d: 86400, day: 86400, days: 86400, week: 604800, weeks: 604800 }
    })
    function unitOf(name) {
        for (var g in unitGroups) if (unitGroups[g].hasOwnProperty(name)) return g
        return ""
    }
    function tempToC(v, u) { return u === "f" ? (v - 32) * 5 / 9 : (u === "k" ? v - 273.15 : v) }
    function tempFromC(c, u) { return u === "f" ? c * 9 / 5 + 32 : (u === "k" ? c + 273.15 : c) }
    function tempName(u) {
        u = u.replace(/^°/, "").replace(/^deg(rees?)?/, "").replace(/^\s+/, "")
        if (u === "c" || u === "celsius") return "c"
        if (u === "f" || u === "fahrenheit") return "f"
        if (u === "k" || u === "kelvin") return "k"
        return ""
    }
    function fmtNum(v) { return String(parseFloat(v.toPrecision(7))) }
    function convertUnits(e) {
        var m = /^(-?[0-9]*\.?[0-9]+)\s*([a-z°\/]+)\s+(?:in|to|as|into)\s+([a-z°\/]+)$/.exec(e)
        if (!m) return null
        var v = parseFloat(m[1]), a = m[2], b = m[3]
        var ta = tempName(a), tb = tempName(b)
        if (ta !== "" && tb !== "") {
            var r = fmtNum(tempFromC(tempToC(v, ta), tb))
            return { ok: true, kind: "unit", text: r + " °" + tb.toUpperCase(), copy: r }
        }
        var ga = unitOf(a), gb = unitOf(b)
        if (ga === "" || ga !== gb) return null
        var out = fmtNum(v * unitGroups[ga][a] / unitGroups[gb][b])
        return { ok: true, kind: "unit", text: out + " " + b, copy: out }
    }
    function fmtDur(s) {
        var h = Math.floor(s / 3600), mi = Math.floor((s % 3600) / 60), se = Math.round(s % 60), p = []
        if (h) p.push(h + " h")
        if (mi) p.push(mi + " min")
        if (se) p.push(se + " s")
        return p.join(" ")
    }
    // "timer 10m", "timer 1h30m tea", "timer 90s", "timer 25" (minutes)
    function parseTimer(e) {
        var rest = e.replace(/^timer\s*/, "").trim()
        var hint = { ok: false, bare: true, kind: "hint", text: "timer: say how long, e.g. timer 10m  ·  timer 1h30m tea  ·  timer 25 (minutes)" }
        if (rest === "") return hint
        var m = /^((?:[0-9]+(?:\.[0-9]+)?\s*(?:hours?|hrs?|h|minutes?|mins?|m|seconds?|secs?|s)(?![a-z])\s*)+|[0-9]+(?:\.[0-9]+)?)\s*(.*)$/.exec(rest)
        if (!m) return hint
        var re = /([0-9]+(?:\.[0-9]+)?)\s*([a-z]*)/g, t, total = 0
        while ((t = re.exec(m[1])) !== null) {
            var n = parseFloat(t[1]), u = t[2].charAt(0)
            total += n * (u === "h" ? 3600 : (u === "s" ? 1 : 60))
        }
        total = Math.round(total)
        if (total < 1) return hint
        if (total > 7 * 86400) return { ok: false, bare: true, kind: "hint", text: "timer: 7 days at most" }
        var label = m[2].trim().substring(0, 80)
        return { ok: true, bare: true, kind: "timer", secs: total, label: label, text: "Timer  ·  " + fmtDur(total) + (label !== "" ? "  ·  " + label : "") }
    }

    function evalCalc(expr) {
        var e = expr.trim().toLowerCase()
        if (e === "") return { ok: false, text: "" }
        if (/^timer(\s|$)/.test(e)) return parseTimer(e)
        var cv = convertUnits(e)
        if (cv) return cv
        // "20% of 50"
        var po = /^([0-9]*\.?[0-9]+)\s*%\s*of\s+(.+)$/.exec(e)
        if (po) e = "(" + po[1] + "/100)*(" + po[2] + ")"
        var v = calcParse(e)
        if (typeof v !== "number" || !isFinite(v)) return { ok: false, text: "…" }
        return { ok: true, text: String(parseFloat(v.toPrecision(12))) }
    }

    // A small expression parser instead of eval(): numbers (1e5), + - * / % ^ (right to left, -2^2 = -4), ! , brackets,
    // implicit multiplication (2pi, 3(4+1)), constants pi / e and a fixed list of functions. Anything else is NaN.
    // It cannot run code, loop, or hang: input is capped and nesting is limited.
    readonly property var calcFns: ({
        sqrt: Math.sqrt, sin: Math.sin, cos: Math.cos, tan: Math.tan, abs: Math.abs, floor: Math.floor, ceil: Math.ceil,
        round: Math.round, exp: Math.exp, ln: Math.log, log: Math.log, log10: Math.log10, log2: Math.log2,
        pow: Math.pow, min: Math.min, max: Math.max, cbrt: Math.cbrt, asin: Math.asin, acos: Math.acos, atan: Math.atan })
    function calcParse(src) {
        if (src.length > 200) return NaN
        var toks = [], rest = src, m
        while (true) {
            rest = rest.replace(/^\s+/, "")
            if (rest === "") break
            if ((m = /^(?:[0-9]+\.?[0-9]*|\.[0-9]+)(?:e[+-]?[0-9]+)?/.exec(rest))) toks.push({ n: parseFloat(m[0]) })
            else if ((m = /^[a-z][a-z0-9]*/.exec(rest))) toks.push({ id: m[0] })
            else if ((m = /^[-+*\/%^!(),]/.exec(rest))) toks.push({ op: m[0] })
            else return NaN
            rest = rest.substring(m[0].length)
        }
        var pos = 0, depth = 0, bad = false, fns = calcFns
        function peekOp(o) { return pos < toks.length && toks[pos].op === o }
        function expr() {
            var v = term()
            while (!bad && (peekOp("+") || peekOp("-"))) { var o = toks[pos++].op; var r = term(); v = o === "+" ? v + r : v - r }
            return v
        }
        function term() {
            var v = unary()
            while (!bad && pos < toks.length) {
                var t = toks[pos]
                if (t.op === "*" || t.op === "/" || t.op === "%") { pos++; var r = unary(); v = t.op === "*" ? v * r : t.op === "/" ? v / r : v % r }
                else if (t.n !== undefined || t.id !== undefined || t.op === "(") v = v * unary()      // implicit multiplication
                else break
            }
            return v
        }
        function unary() {
            if (peekOp("-")) { pos++; return -unary() }
            if (peekOp("+")) { pos++; return unary() }
            return power()
        }
        function power() {
            var b = postfix()
            if (!bad && peekOp("^")) { pos++; return Math.pow(b, unary()) }
            return b
        }
        function postfix() {
            var v = primary()
            while (!bad && peekOp("!")) {
                pos++
                if (v < 0 || v > 170 || Math.floor(v) !== v) { bad = true; return NaN }
                var f = 1
                for (var i = 2; i <= v; i++) f *= i
                v = f
            }
            return v
        }
        function primary() {
            if (pos >= toks.length || ++depth > 40) { bad = true; return NaN }
            var t = toks[pos++], v
            if (t.n !== undefined) v = t.n
            else if (t.op === "(") { v = expr(); if (!peekOp(")")) bad = true; else pos++ }
            else if (t.id === "pi") v = Math.PI
            else if (t.id === "e") v = Math.E
            else if (t.id !== undefined && fns[t.id] && peekOp("(")) {
                pos++
                var args = []
                if (!peekOp(")")) { args.push(expr()); while (!bad && peekOp(",")) { pos++; args.push(expr()) } }
                if (!peekOp(")")) bad = true; else pos++
                v = bad ? NaN : fns[t.id].apply(null, args)
            } else bad = true
            depth--
            return bad ? NaN : v
        }
        var out = expr()
        return (bad || pos !== toks.length) ? NaN : out
    }

    // ---- >games / >game <name>: the game library (hgl list --json) as extra rows in the commands list; Enter runs the game ("game:<id>").
    // ">" and a game's name (">cyberpunk") finds it too, among the commands
    readonly property bool gameQuery: mode === "cmd" && /^>\s*games?(\s|$)/i.test(q0)
    readonly property string gameArg: gameQuery ? q0.replace(/^>\s*games?\s*/i, "").trim() : ""
    property var gameList: []
    onModeChanged: if (mode === "cmd" && !gamesProc.running) gamesProc.running = true      // read the library each time you start typing ">"
    Process {
        id: gamesProc
        command: [Quickshell.env("HOME") + "/.config/Halcyon/bin/hgl", "list", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                var l = []
                try { l = JSON.parse(text) } catch (e) { l = [] }
                root.gameList = Array.isArray(l) ? l : []
                if (root.mode === "cmd") root.refresh()
            }
        }
    }
    function gameRows(cq) {
        var out = []
        if (cmdCategory !== "all" && cmdCategory !== "games") return out
        var byName = !gameQuery                          // ">" and a name: only games whose name has it, ranked in between the commands
        if (byName && cq.length < 2) return out
        var ga = (byName ? cq : gameArg).toLowerCase()
        for (var gi = 0; gi < gameList.length; gi++) {
            var gm = gameList[gi]
            if (!gm || !gm.id) continue
            var gn = String(gm.name || gm.id).toLowerCase()
            var gr = byName ? (gn.indexOf(ga) === 0 ? 4.5 : (gn.indexOf(ga) >= 0 ? 3.5 : 0))
                            : (ga === "" ? 5 : (gn.indexOf(ga) === 0 ? 8 : (gn.indexOf(ga) >= 0 ? 7 : (ga.length > 1 && fuzzy(ga, gn) ? 6 : 0))))
            if (gr === 0) continue
            if (gm.fav) gr += byName ? 0.5 : 10          // favourites first (the star on the row, or Ctrl+F, toggles it); among commands only within their tier
            var why = gm.running ? "Running now" : (gm.status === "attention" ? "Needs attention: " + (gm.statusReason || "see hgl show " + gm.id) : "Enter to play")
            var gname = gm.name || gm.id
            var old = gameRowCache[gm.id]
            var row = (old && old.name === gname && old.desc === why && old.fav === !!gm.fav) ? old
                    : { id: "game:" + gm.id, name: gname, desc: why, glyph: 0xF0297, kw: "", cat: "games", fav: !!gm.fav }
            gameRowCache[gm.id] = row
            out.push({ c: row, r: gr, i: -1000 + gi })
        }
        return out
    }
    property var gameRowCache: ({})

    // star / unstar a game (hgl set <id> fav on|off); the list is re-read so it moves at once
    property string favSel: ""             // the game just starred stays selected while the list re-sorts
    Process {
        id: favProc
        onExited: if (!gamesProc.running) gamesProc.running = true
    }
    // favourites for every command (not only games): ids in ~/.local/state/island/cmd-favs.txt, one per line. A starred command is listed first
    // in ">" (always, even if you never use it) and first among the matches while you search; in the grouped ">." list it keeps its group.
    property var cmdFavs: ({})
    function isFav(c) { return !!c && (c.id.indexOf("game:") === 0 ? !!c.fav : root.cmdFavs[c.id] === true) }
    Process {
        running: true
        command: ["sh", "-c", "cat ~/.local/state/island/cmd-favs.txt 2>/dev/null"]
        stdout: SplitParser {
            onRead: d => {
                var id = d.trim()
                if (id) { var f = Object.assign({}, root.cmdFavs); f[id] = true; root.cmdFavs = f }
            }
        }
        onExited: root.refresh()
    }
    function toggleCmdFav(c) {
        var on = root.cmdFavs[c.id] !== true
        var f = Object.assign({}, root.cmdFavs)
        if (on) f[c.id] = true; else delete f[c.id]
        root.cmdFavs = f
        Quickshell.execDetached(["sh", "-c", on
            ? "mkdir -p ~/.local/state/island; f=~/.local/state/island/cmd-favs.txt; grep -qxF -- \"$0\" \"$f\" 2>/dev/null || echo \"$0\" >> \"$f\""
            : "f=~/.local/state/island/cmd-favs.txt; grep -vxF -- \"$0\" \"$f\" > \"$f.tmp\" 2>/dev/null; mv -f \"$f.tmp\" \"$f\" 2>/dev/null; true", c.id])
        favSel = c.id                                       // the command just starred stays selected while the list re-sorts
        refresh()
    }
    function toggleFav(i) {
        var c = cmdResults[i]
        if (c && c.id.indexOf("game:") !== 0) { toggleCmdFav(c); return }
        if (!c || favProc.running) return
        for (var k = 0; k < gameList.length; k++)          // flip it here too, so the star answers before hgl does
            if (gameList[k] && "game:" + gameList[k].id === c.id) gameList[k].fav = !c.fav
        favProc.command = [Quickshell.env("HOME") + "/.config/Halcyon/bin/hgl", "set", c.id.substring(5), "fav", c.fav ? "off" : "on"]
        favProc.running = true
        favSel = c.id
        refresh()
    }

    function refresh() {
        dirty = false
        if (mode === "cmd") {
            var cq = q0.substring(1).trim().toLowerCase()
            if (cq === ".") cq = ""                          // ">." = everything
            var outc = [], total = 0, nfav = 0
            var shortList = cq === "" && !cmdAll && root.cmdCategory === "all"
            // ">builders " (set by a group row): only that group's commands, the rest of the text filters them
            var gk = "", mq = cq
            for (var gi = 0; gi < groupKeys.length; gi++)
                if (cq.indexOf(groupKeys[gi] + " ") === 0) { gk = groupKeys[gi]; mq = cq.substring(gk.length + 1).trim(); break }
            var gscore = {}
            for (var gc = 0; gc < commands.length; gc++) if (commands[gc].grp) gscore[commands[gc].grp] = Math.max(gscore[commands[gc].grp] || 0, score("cmd:" + commands[gc].id))
            for (var c = 0; c < commands.length; c++) {
                var cm = commands[c]
                if (gk !== "") { if (cm.grp !== gk) continue }
                else if (cq === "" && (cm.grp || cm.hide === true)) continue       // folded into a group row, or only found by typing
                if (root.cmdCategory !== "all" && cm.cat !== root.cmdCategory) continue
                if (cm.id === "games-stop" && root.runningGame === "") continue
                if ((cm.id === "firewall" || cm.id === "firewall-dashboard") && !root.firewallInstalled) continue
                if (cm.id === "exceptions" && !root.antivirusInstalled) continue
                if (cm.cat === "security" && !root.securityOn) continue
                total++
                if (shortList) {                             // used: by how much (always above the core ones); core: in its own order
                    var us = cm.group ? (gscore[cm.group] || 0) : score("cmd:" + cm.id), ci = cmdCore.indexOf(cm.id)
                    if (root.cmdFavs[cm.id] === true) { nfav++; outc.push({ c: cm, r: 2000, i: c }) }          // starred: always first
                    else if (cm.id === "games-stop") outc.push({ c: cm, r: 1000, i: c })
                    else if (us >= 0.3) outc.push({ c: cm, r: 100 + us, i: c })
                    else if (ci >= 0) outc.push({ c: cm, r: 1 - ci / 100, i: c })
                    continue
                }
                var nm = cm.name.toLowerCase()
                var r = 1
                if (mq !== "") {
                    if (nm.indexOf(mq) === 0) r = 4
                    else if (nm.indexOf(mq) >= 0) r = 3
                    else if ((cm.kw + " " + cm.desc + " " + (cm.cat || "")).toLowerCase().indexOf(mq) >= 0) r = 2
                    else if (mq.length > 1 && fuzzy(mq, nm)) r = 1
                    else continue
                }
                // starred: first of all with nothing typed; while you search only above matches of the same strength, so a star that
                // matches by a keyword ("settings" is one of Game Center's) never beats the command whose name you are typing
                if (root.cmdFavs[cm.id] === true && !root.cmdGrouped) r += mq === "" ? 10 : 0.5
                // ">game": the games come in as rows of 5 (starred ones 15). A command called "Game ..." (Game Center) goes above the
                // unstarred games, and a starred one above every game: the star means "this first"
                if (root.gameQuery && r >= 4) r = root.cmdFavs[cm.id] === true ? 20 : 5.5
                outc.push({ c: cm, r: r, i: c })
            }
            if (gk === "") outc = outc.concat(root.gameRows(cq))
            outc.sort(function (x, y) { return (y.r - x.r) || (root.cmdRank(x.c) - root.cmdRank(y.c)) || (x.i - y.i) })
            if (shortList && outc.length > Math.max(cmdShort, nfav)) outc = outc.slice(0, Math.max(cmdShort, nfav))
            cmdTucked = shortList ? Math.max(0, total - outc.length) : 0
            var ncmd = outc.map(function (o) { return o.c })
            infoIdx = -1
            if (!sameList(ncmd, cmdResults)) {
                prevCmds = lastListMode === "cmd" ? cmdResults : []
                cmdResults = ncmd
            }
            lastListMode = "cmd"
            var sel = 0
            if (favSel !== "") for (var fi = 0; fi < ncmd.length; fi++) if (ncmd[fi].id === favSel) { sel = fi; break }
            cmdList.currentIndex = sel
            return
        }
        if (mode === "calc" || aiMode || mode === "install") return

        var showAll = mode === "all"
        var apps = DesktopEntries.applications.values
        var q = (showAll ? q0.substring(1) : query).trim().toLowerCase()
        var out = []
        for (var i = 0; i < apps.length; i++) {
            var a = apps[i]
            if (a.noDisplay) continue
            var ix = info(a)
            if (!showAll && ix.hidden) continue
            var name = ix.name
            var rank = 1
            if (q !== "") {
                if (name.indexOf(q) === 0) rank = 5
                else if (name.indexOf(" " + q) >= 0) rank = 4
                else if (name.indexOf(q) >= 0) rank = 3
                else if (ix.extra.indexOf(q) >= 0) rank = 2
                else if (q.length > 1 && fuzzy(q, name)) rank = 1
                else continue
            }
            out.push({ e: a, rank: rank, s: score(a.id) })
        }
        if (showAll && q === "") {
            out.sort(function (x, y) { return x.e.name.localeCompare(y.e.name) })
        } else {
            out.sort(function (x, y) {
                return (y.rank - x.rank) || (y.s - x.s) || x.e.name.localeCompare(y.e.name)
            })
        }
        // nothing typed: only what you actually use (padded a little on a fresh install)
        if (!showAll && q === "") {
            var used = out.filter(function (o) { return o.s > 0.02 }).slice(0, 12)
            if (used.length < 6) {
                var have = {}
                used.forEach(function (o) { have[o.e.id] = true })
                var pad = out.filter(function (o) { return !have[o.e.id] })
                    .sort(function (x, y) { return x.e.name.localeCompare(y.e.name) })
                used = used.concat(pad.slice(0, 12 - used.length))
            }
            out = used
        }
        if (glass && !showAll && q === "") out = []         // nothing typed: nothing listed (and Enter has nothing to open)
        var nres = out.map(function (o) { return o.e })
        if (!sameList(nres, results)) {
            prevApps = lastListMode === "apps" ? results : []
            results = nres
        }
        lastListMode = "apps"
        grid.currentIndex = 0
    }

    function iconFor(e) {
        var ic = e && e.icon ? e.icon : ""
        if (!ic) return Quickshell.iconPath("application-x-executable")
        if (ic.indexOf("/") === 0) return "file://" + ic
        return Quickshell.iconPath(ic, "application-x-executable")
    }

    function launch(i) {
        var e = results[i]
        if (!e) return
        saveHistory(query)
        bumpScore(e.id)
        // usage.log ranks the launcher; launch-times.log ("<unix time> <id>") tells Startup & processes > Unused when an app was last started
        Quickshell.execDetached(["sh", "-c", "mkdir -p ~/.local/state/island && echo \"$0\" >> ~/.local/state/island/usage.log && echo \"$(date +%s) $0\" >> ~/.local/state/island/launch-times.log", e.id])
        e.execute()
        closeRequested()
    }

    // `island command games` (and the Games row) opens the bar on the game list
    property string pendingQuery: ""
    function applyPending() {
        if (pendingQuery === "") return
        input.text = pendingQuery
        input.cursorPosition = input.text.length
        pendingQuery = ""
    }
    function openGames() {
        pendingQuery = ">game "
        if (active) applyPending()
    }
    function runCmd(i) {
        var c = cmdResults[i]
        if (!c) return
        if (c.confirm && pendingConfirm !== c.id) { pendingConfirm = c.id; return }
        pendingConfirm = ""
        saveHistory(query)
        if (c.id.indexOf("game:") !== 0) {      // remembered, so it stays in the short ">" list (cmdCore)
            bumpScore("cmd:" + c.id)
            Quickshell.execDetached(["sh", "-c", "mkdir -p ~/.local/state/island && echo \"$0\" >> ~/.local/state/island/usage.log", "cmd:" + c.id])
        }
        if (c.id === "calc") {            // stay in the bar, switch to calculator mode
            input.text = "="
            input.cursorPosition = 1
            return
        }
        if (c.id === "install") {         // stay in the bar: "+" searches the repos, the AUR and Flathub
            input.text = "+"
            input.cursorPosition = 1
            return
        }
        if (c.id === "ask" || c.id === "do") {
            input.text = ">" + c.id + " "
            input.cursorPosition = input.text.length
            return
        }
        if (c.group) {                    // a group row: stay in the bar, open that group's list
            input.text = ">" + c.group + " "
            input.cursorPosition = input.text.length
            return
        }
        if (c.id === "games") {           // stay in the bar: the game list (last played first)
            openGames()
            return
        }
        commandRequested(c.id)
        closeRequested()
    }

    function copyCalc() {
        if (!calcOut.ok) return
        saveHistory(query)
        if (calcOut.kind === "timer") {
            // a transient user timer unit: it keeps counting if the shell restarts and uses no memory while it waits
            var what = calcOut.label !== "" ? calcOut.label : fmtDur(calcOut.secs)
            Quickshell.execDetached(["systemd-run", "--user", "--quiet", "--unit=halcyon-timer-" + Date.now(), "--on-active=" + calcOut.secs + "s",
                                     "notify-send", "-a", "Halcyon", "-i", "alarm-symbolic", "Timer done", what])
            Quickshell.execDetached(["notify-send", "-a", "Halcyon", "-i", "alarm-symbolic", "Timer set", fmtDur(calcOut.secs) + (calcOut.label !== "" ? "  ·  " + calcOut.label : "")])
        } else {
            Quickshell.execDetached(["wl-copy", calcOut.copy !== undefined ? calcOut.copy : calcOut.text])
        }
        closeRequested()
    }

    // ---- >ask / >do (scripts/halcyon-ai.py). One run per Enter; the answer belongs to the text it was asked for
    readonly property string aiArg: aiMode ? q0.replace(/^>\s*(ask|do)\s+/i, "").trim() : ""
    property string aiFor: ""              // mode + text the answer below is for
    property string aiText: ""
    property bool aiOk: true
    property bool aiConfirm: false         // >do: the action ends something (close, log out ...): Enter again does it
    property var aiOpen: null              // >ask about Halcyon itself: the guide's place, { settings: group } or { command: id }; Enter goes there
    readonly property bool aiFresh: aiFor === mode + "\u0001" + aiArg
    readonly property string aiScript: Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-ai.py"
    function aiEnter() {
        if (aiArg === "" || aiProc.running) return
        if (mode === "ask" && aiFresh && aiOk && aiOpen) {                // a guide: Enter opens the setting it is about
            saveHistory(query)
            commandRequested(aiOpen.settings ? "settings:" + aiOpen.settings : aiOpen.command)
            closeRequested()
            return
        }
        if (mode === "ask" && aiFresh && aiOk && aiText !== "") {          // the answer is there: Enter copies it
            saveHistory(query)
            Quickshell.execDetached(["wl-copy", aiText])
            closeRequested()
            return
        }
        var yes = mode === "do" && aiFresh && aiConfirm
        saveHistory(query)
        aiFor = mode + "\u0001" + aiArg
        aiText = ""; aiOk = true; aiConfirm = false; aiOpen = null
        aiProc.command = ["python3", aiScript, mode, "--json"].concat(yes ? ["--yes"] : []).concat([aiArg])
        aiProc.running = true
    }
    Process {
        id: aiProc
        stdout: StdioCollector {
            onStreamFinished: {
                var d = null
                try { d = JSON.parse(text) } catch (e) { d = null }
                if (!d) { root.aiOk = false; root.aiText = "No answer (is python3 there?)"; return }
                root.aiOk = d.ok === true
                root.aiText = d.ok ? d.text : d.error
                root.aiConfirm = d.ok === true && d.confirm === true && d.done !== true
                root.aiOpen = d.ok === true && (d.kind === "howto" || d.kind === "explain") && d.open ? d.open : null
                if (d.ok && d.done === true) aiCloseT.restart()
            }
        }
    }
    Timer { id: aiCloseT; interval: 650; onTriggered: root.closeRequested() }

    Timer { id: staggerT; interval: 600; onTriggered: root.stagger = false }

    onActiveChanged: {
        if (active) {
            stagger = true
            staggerT.restart()
            lastListMode = ""
            var had = query
            input.text = ""
            query = ""
            cmdCategory = "all"
            infoIdx = -1
            closeMenu()
            instResults = []
            loadHidden()
            pendingConfirm = ""
            histIdx = -1; histDraft = ""
            // rebuilding the grid while the island starts to grow is what made opening choppy: only do it when it is needed
            if (had !== "" || dirty) refresh()
            else grid.currentIndex = 0             // the arrows start from the first app
            Qt.callLater(function () { input.forceActiveFocus() })
            if (pendingQuery !== "") Qt.callLater(applyPending)
        }
    }

    Component.onCompleted: { refresh(); loadHidden() }

    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { root.appIdx = ({}); refreshT.restart() }
    }
    Timer { id: refreshT; interval: 150; onTriggered: root.refresh() }

    Process {
        running: true
        command: ["sh", "-c", "f=~/.local/state/island/launcher-history.log; [ -f \"$f\" ] || exit 0; if [ \"$(wc -l < \"$f\")\" -gt 200 ]; then tail -n 100 \"$f\" > \"$f.tmp\" && mv -f \"$f.tmp\" \"$f\"; fi; tail -n 100 \"$f\" 2>/dev/null"]
        stdout: SplitParser { onRead: d => root.pushHistory(d) }
    }

    Process {
        running: true
        command: ["sh", "-c", "f=~/.local/state/island/usage.log; [ -f \"$f\" ] || exit 0; if [ \"$(wc -l < \"$f\")\" -gt 4000 ]; then tail -n 3000 \"$f\" > \"$f.tmp\" && mv -f \"$f.tmp\" \"$f\"; fi; tail -n 3000 \"$f\" 2>/dev/null"]
        stdout: SplitParser {
            onRead: d => {
                var id = d.trim()
                if (id) root.bumpScore(id)
            }
        }
        onExited: root.refresh()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        // ---------- search bar ----------
        Rectangle {
            id: bar
            Layout.fillWidth: true
            Layout.preferredHeight: root.searchH
            radius: root.glass ? root.th.pillR : 12
            // new: a soft pill, no outline and no glow. Glass search: the theme decides (field = the usual box, clear = a faint wash, none = no box)
            color: root.glass ? (root.th.pillFill === "field" ? Qt.alpha(root.pal.surface, 0.85)
                                : root.th.pillFill === "clear" ? Qt.alpha(root.pal.text, root.pal.light ? 0.06 : 0.07) : "transparent")
                              : (root.pal.zen ? root.pal.field : Qt.alpha(root.pal.surface, 0.85))
            border.width: root.glass ? (root.th.pillFill === "none" ? 0 : 1) : root.pal.bw
            border.color: input.activeFocus ? root.pal.lineFocus : (root.glass && root.th.border === "glow" ? Qt.alpha(root.pal.accent, 0.45) : root.pal.line)
            Behavior on border.color { ColorAnimation { duration: 180; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }

            // soft glow while typing
            Rectangle {
                anchors.fill: parent
                anchors.margins: -4
                radius: parent.radius + 4
                color: "transparent"
                border.width: 4
                border.color: root.pal.accent
                opacity: input.activeFocus && !root.pal.zen && !(root.glass && root.th.pillFill === "none") ? 0.07 : 0
                Behavior on opacity { NumberAnimation { duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
            }

            // a pill without a box (Obsidian, Haze) is told apart from its list by one line
            Rectangle {
                visible: root.glass && root.th.pillFill === "none" && root.query.trim() !== ""
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: -7; leftMargin: 4; rightMargin: 4 }
                height: 1
                color: root.pal.line
            }

            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                id: mag
                x: root.pal.zen ? 22 : 18
                anchors.verticalCenter: parent.verticalCenter
                color: root.glass ? (root.th.mag === "accent" ? root.pal.accent : root.pal.muted) : (root.pal.zen ? root.pal.muted : root.pal.accent)
                text: String.fromCodePoint(root.aiMode ? (root.mode === "do" ? 0xF06A9 : 0xF0B79) : (root.mode === "install" ? 0xF01DA : root.mode === "cmd" ? 0xF0493 : (root.mode === "calc" ? 0xF00EB : (root.mode === "all" ? 0xF003B : 0xF0349))))
                font.family: root.pal.font
                font.pixelSize: root.glass ? Math.round(root.th.pillPx * 1.1) : 18
            }
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                visible: input.text === ""
                anchors.left: input.left
                anchors.verticalCenter: parent.verticalCenter
                text: ""                       // no hint text: the field is just a field
                color: root.pal.muted
                font.family: root.pal.uiFont
                font.pixelSize: root.glass ? root.th.pillPx : (root.pal.zen ? 16 : 15)
            }
            TextInput { font.hintingPreference: Font.PreferNoHinting;
                id: input
                anchors.left: mag.right
                anchors.leftMargin: 12
                anchors.right: badge.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                color: root.pal.text
                selectionColor: root.pal.accent
                selectedTextColor: root.pal.bg
                font.family: root.pal.uiFont
                font.pixelSize: root.glass ? root.th.pillPx : (root.pal.zen ? 16 : 15)
                clip: true
                onTextChanged: { root.query = text; root.pendingConfirm = ""; if (root.menuOpen) root.closeMenu(); if (!root.histBusy) root.histIdx = -1; root.refresh() }

                // Up / Down / Left / Right walk through the apps as soon as the bar opens (in the command list Up / Down move the selection)
                // Ctrl+Up / Ctrl+Down with the box empty: older / newer searches (then plain Up / Down keep paging until you type)
                // Tab / Shift+Tab (or Ctrl+N / Ctrl+P): next / previous result;  Ctrl+Up / Ctrl+Down with something typed: a row up / down
                Keys.onPressed: e => {
                    var cmd = root.mode === "cmd", calc = root.mode === "calc"
                    var ctrl = (e.modifiers & Qt.ControlModifier) !== 0
                    // unless you are paging through old searches, the arrow keys walk through the apps from the moment the bar opens:
                    // Up / Down a row, Left / Right one app. Shift / Alt + Left / Right and Ctrl + Left / Right still move the text cursor.
                    var nav = root.gridMode && root.results.length > 0 && root.histIdx === -1
                    var hist = root.query === "" || root.histIdx !== -1
                    var plain = (e.modifiers & (Qt.ControlModifier | Qt.ShiftModifier | Qt.AltModifier | Qt.MetaModifier)) === 0
                    // the app menu has the keyboard while it is open: Up / Down / Tab move, Enter does the row, Esc / Left / Ctrl+K close it
                    if (root.menuOpen) {
                        var mn = root.menuRows.length
                        if (e.key === Qt.Key_Escape || e.key === Qt.Key_Left || (ctrl && e.key === Qt.Key_K)) root.closeMenu()
                        else if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab || (ctrl && e.key === Qt.Key_N)) { root.menuSel = (root.menuSel + 1) % mn; root.menuArm = "" }
                        else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab || (ctrl && e.key === Qt.Key_P)) { root.menuSel = (root.menuSel - 1 + mn) % mn; root.menuArm = "" }
                        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) root.menuRun(root.menuSel)
                        e.accepted = true
                        return
                    }
                    // "+name": the install list
                    if (root.mode === "install" && e.key !== Qt.Key_Escape) {
                        if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab || (ctrl && e.key === Qt.Key_N)) { root.stepInst(1); e.accepted = true; return }
                        if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab || (ctrl && e.key === Qt.Key_P)) { root.stepInst(-1); e.accepted = true; return }
                        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { root.installRow(root.instSel); e.accepted = true; return }
                    }
                    if (ctrl && e.key === Qt.Key_K && root.gridMode && root.results.length > 0) { root.openMenu(grid.currentIndex); e.accepted = true; return }
                    if ((e.modifiers & Qt.AltModifier) && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && root.gridMode && root.results.length > 0) {
                        root.openMenu(grid.currentIndex); e.accepted = true; return
                    }
                    if (e.key === Qt.Key_Escape) { if (root.infoIdx >= 0) root.infoIdx = -1; else root.closeRequested(); e.accepted = true }
                    else if (e.key === Qt.Key_Down) {
                        if (cmd) { cmdList.incrementCurrentIndex(); root.pendingConfirm = "" }
                        else if (ctrl && hist) root.histStep(-1)
                        else if (ctrl) { if (!calc) root.moveSel(1) }
                        else if (nav) root.moveSel(1)
                        else root.histStep(-1)
                        e.accepted = true
                    }
                    else if (e.key === Qt.Key_Up) {
                        if (cmd) { cmdList.decrementCurrentIndex(); root.pendingConfirm = "" }
                        else if (ctrl && hist) root.histStep(1)
                        else if (ctrl) { if (!calc) root.moveSel(-1) }
                        else if (nav) root.moveSel(-1)
                        else root.histStep(1)
                        e.accepted = true
                    }
                    else if (cmd && ctrl && e.key === Qt.Key_F) { root.toggleFav(cmdList.currentIndex); e.accepted = true }
                    else if (e.key === Qt.Key_Tab || (ctrl && e.key === Qt.Key_N)) {
                        if (cmd) { cmdList.incrementCurrentIndex(); root.pendingConfirm = "" } else if (!calc) root.stepResult(1)
                        e.accepted = true
                    }
                    else if (e.key === Qt.Key_Backtab || (ctrl && e.key === Qt.Key_P)) {
                        if (cmd) { cmdList.decrementCurrentIndex(); root.pendingConfirm = "" } else if (!calc) root.stepResult(-1)
                        e.accepted = true
                    }
                    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                        if (root.aiMode) root.aiEnter()
                        else if (cmd) root.runCmd(cmdList.currentIndex)
                        else if (calc) root.copyCalc()
                        else root.launch(grid.currentIndex)
                        e.accepted = true
                    }
                }
            }

            // current mode, so "." / ">" / "=" are never a mystery
            Rectangle {
                id: badge
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                height: 24
                width: 0                        // the mode word ("Apps", "commands", ...) is gone: the icon on the left already changes with the mode
                visible: false
                radius: 12
                // new: just the word, quietly ("Apps"), as the mode is a fact and not a button
                color: root.pal.zen ? "transparent" : Qt.alpha(root.pal.accent, 0.14)
                Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.88, 0.34, 1, 1, 1] } }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    id: badgeTxt
                    anchors.centerIn: parent
                    readonly property string word: root.mode === "ask" ? "ask" : (root.mode === "do" ? "do" : (root.mode === "cmd" ? "commands" : (root.mode === "calc" ? "calculator" : (root.mode === "all" ? "all apps" : "apps"))))
                    text: root.pal.zen ? root.pal.cap(word) : word
                    color: root.pal.zen ? root.pal.muted : root.pal.accent
                    font.family: root.pal.uiFont
                    font.pixelSize: root.pal.zen ? 12 : 11
                    font.weight: root.pal.zen ? Font.Normal : Font.Medium
                    font.letterSpacing: root.pal.zen ? 0 : 0.4
                }
            }
        }

        // ---------- section label & category tabs ----------
        RowLayout {
            visible: root.mode === "cmd" && !root.pal.zen && !root.aiMode      // only the command category tabs are left, no section word
            Layout.fillWidth: true
            Layout.leftMargin: 10
            Layout.rightMargin: 10
            spacing: 8

            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                visible: false                  // "MOST USED" / "RESULTS" / "ALL APPS": removed
                // the new style: the label sits in the middle, over the middle of the apps
                Layout.fillWidth: root.pal.zen
                horizontalAlignment: root.pal.zen ? Text.AlignHCenter : Text.AlignLeft
                readonly property string word: root.mode === "cmd" ? "COMMANDS"
                    : root.mode === "all" ? "ALL APPS · " + root.results.length
                    : (root.query === "" ? "MOST USED" : "RESULTS")
                text: root.pal.zen ? root.pal.cap(word) : word
                color: root.pal.muted
                font.family: root.pal.uiFont
                font.pixelSize: root.pal.zen ? 12 : 10
                font.weight: root.pal.zen ? Font.Normal : Font.Medium
                font.letterSpacing: root.pal.zen ? 0 : 1.4
                Layout.alignment: Qt.AlignVCenter
            }

            Item { visible: !root.pal.zen; Layout.fillWidth: true }

            CatTabs {
                visible: root.mode === "cmd" && !root.pal.zen
                Layout.alignment: Qt.AlignVCenter
            }
        }

        // ---------- apps: one calm list, best match first (`grid` above only holds the selection) ----------
        RoundMask { id: slistMask; width: slist.width; height: slist.height; topRadius: root.pal.rMd; bottomRadius: root.pal.rMd }
        ListView {
            id: slist
            visible: root.gridMode && root.results.length > 0 && !root.menuOpen
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            layer.enabled: true         // curved edges: the content is cut by slistMask (RoundMask.qml), not by a straight line
            layer.effect: MultiEffect { maskEnabled: true; maskSource: slistMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
            spacing: root.glass ? root.th.rowGap : 2
            model: root.results
            currentIndex: grid.currentIndex
            boundsBehavior: Flickable.StopAtBounds
            onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
            delegate: Item {
                id: srow
                required property var modelData
                required property int index
                readonly property bool cur: index === grid.currentIndex
                readonly property bool querying: root.mode === "apps" && root.query.trim() !== ""
                readonly property bool searching: querying || root.mode === "all"
                // one line of context while you search: the app's own generic name, else its comment. The best match says so
                // in front of it, so the first row reads as a sentence instead of a bare label ("." lists A-Z: no best match there).
                readonly property string sub: {
                    var g = String(srow.modelData.genericName || "").trim()
                    if (g !== "") return g
                    var c = String(srow.modelData.comment || "").trim()
                    return c
                }
                readonly property string subLine: true ? ""        // no second line of text under an app
                    : !searching ? ""
                    : querying && index === 0 ? (sub !== "" ? "Best match  ·  " + sub : "Best match")
                    : sub
                width: slist.width
                height: root.glass ? root.th.rowH : 50
                // how the chosen row shows (Glass search: the theme; else the tint + bar)
                readonly property string selKind: root.glass ? root.th.sel : "tint"
                readonly property bool selNeutral: root.glass && root.th.selTone === "neutral"
                readonly property color selBase: selNeutral ? root.pal.text : root.pal.accent
                readonly property bool showSub: srow.subLine !== "" && (!root.glass || root.th.sub)
                property real appear: 0
                opacity: Math.min(1, srow.appear * 1.6)
                transform: Translate { y: (1 - srow.appear) * 16 }
                Component.onCompleted: { if (root.pal && root.pal.motion > 0.05 && !root.wasShown(root.prevApps, srow.modelData.id)) sEnter.start(); else srow.appear = 1 }
                SequentialAnimation {
                    id: sEnter
                    PauseAnimation { duration: root.stagger ? Math.round((40 + Math.min(srow.index, 12) * 22) * root.speedK) : 0 }
                    NumberAnimation {
                        target: srow; property: "appear"; to: 1
                        duration: Math.max(80, Math.round(380 * root.speedK))
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: root.pal ? root.pal.curveSize : [0.34, 0.8, 0.34, 1, 1, 1]
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    radius: root.glass ? root.th.rowR : 14
                    color: srow.cur ? (srow.selKind === "tint" ? Qt.alpha(srow.selBase, 0.14)
                                     : srow.selKind === "soft" ? Qt.alpha(srow.selBase, srow.selNeutral ? 0.10 : 0.18)
                                     : srow.selKind === "bar" ? Qt.alpha(srow.selBase, 0.07)
                                     : Qt.alpha(srow.selBase, 0.06))
                               : (sma.containsMouse ? Qt.alpha(root.pal.text, 0.05) : "transparent")
                    border.width: srow.cur && srow.selKind === "outline" ? 1 : 0
                    border.color: Qt.alpha(srow.selBase, 0.65)
                    Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                }
                // the keyboard selection gets a second cue beside the tint, so it is findable while scanning the list
                Rectangle {
                    visible: srow.cur && (srow.selKind === "tint" || srow.selKind === "bar")
                    anchors { left: parent.left; leftMargin: 2; top: parent.top; bottom: parent.bottom; topMargin: 11; bottomMargin: 11 }
                    width: 3
                    radius: 1.5
                    color: root.pal.accent
                }
                Row {
                    anchors { left: parent.left; leftMargin: 14; right: parent.right; rightMargin: 84; verticalCenter: parent.verticalCenter }
                    spacing: 12
                    Item {
                        id: ico
                        anchors.verticalCenter: parent.verticalCenter
                        width: root.glass ? Math.max(root.th.iconPx, root.th.tile) : 30
                        height: width
                        // Glass themes may set the icon on a rounded tile
                        Rectangle {
                            visible: root.glass && root.th.tile > 0
                            anchors.fill: parent
                            radius: root.th.tileR
                            color: Qt.alpha(root.pal.text, 0.08)
                        }
                        Image {
                            anchors.centerIn: parent
                            width: root.glass ? root.th.iconPx : 30
                            height: width
                            sourceSize: Qt.size(width * 2, width * 2)
                            source: root.iconFor(srow.modelData)
                            asynchronous: true
                            smooth: true
                        }
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - ico.width - parent.spacing
                        spacing: 1
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            width: parent.width
                            elide: Text.ElideRight
                            text: srow.modelData.name
                            color: root.pal.text
                            font.family: root.pal.uiFont
                            font.pixelSize: root.glass ? Math.max(13, Math.round(root.th.rowH * 0.27)) : 14
                            font.weight: Font.Medium
                        }
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            visible: srow.showSub
                            width: parent.width
                            elide: Text.ElideRight
                            text: srow.subLine
                            color: root.pal.muted
                            font.family: root.pal.uiFont
                            font.pixelSize: 11
                        }
                    }
                }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    visible: srow.cur && (!root.glass || root.th.enter)
                    anchors { right: parent.right; rightMargin: 46; verticalCenter: parent.verticalCenter }
                    text: "Enter"
                    color: root.glass && root.th.border === "glow" ? root.pal.accent : root.pal.muted
                    font.family: root.pal.uiFont
                    font.pixelSize: 11
                }
                MouseArea {
                    id: sma
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onPositionChanged: m => {
                        var g = mapToItem(root, m.x, m.y)
                        if (Math.abs(g.x - root.hx) > 1 || Math.abs(g.y - root.hy) > 1) { root.hx = g.x; root.hy = g.y; grid.currentIndex = srow.index }
                    }
                    onClicked: m => { if (m.button === Qt.RightButton) root.openMenu(srow.index); else root.launch(srow.index) }
                }
                // the same menu for a touchpad without a right click: a quiet "..." on the chosen row (or the one under the pointer)
                Rectangle {
                    id: moreBtn
                    visible: srow.cur || sma.containsMouse || moreMa.containsMouse
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    width: 30; height: 26; radius: 9
                    color: moreMa.containsMouse ? Qt.alpha(root.pal.text, 0.12) : "transparent"
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        anchors.centerIn: parent
                        text: "\u22EF"
                        color: moreMa.containsMouse ? root.pal.text : root.pal.muted
                        font.family: root.pal.uiFont
                        font.pixelSize: 16
                    }
                    MouseArea { id: moreMa; anchors.fill: parent; hoverEnabled: true; onClicked: root.openMenu(srow.index) }
                }
            }
        }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            visible: root.gridMode && root.results.length === 0 && !(root.glass && root.query.trim() === "")
            text: root.mode === "all" ? "No app matches that" : "No apps found — type  .  to see every app,  >  for commands"
            color: root.pal.muted
            font.family: root.pal.uiFont
            font.pixelSize: 13
            Layout.leftMargin: 10
            Layout.fillHeight: true
            verticalAlignment: Text.AlignVCenter
        }

        // ---------- app menu: what fits this app (scripts/app-manager.py) ----------
        Item {
            id: amenu
            visible: root.menuOpen
            Layout.fillWidth: true
            Layout.fillHeight: true

            Item {
                id: amHead
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 48
                Image {
                    id: amIcon
                    anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                    width: 28; height: 28
                    sourceSize: Qt.size(56, 56)
                    source: root.results[root.menuFor] ? root.iconFor(root.results[root.menuFor]) : ""
                    asynchronous: true
                    smooth: true
                }
                Column {
                    anchors { left: amIcon.right; leftMargin: 12; right: amEsc.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    spacing: 1
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        width: parent.width
                        elide: Text.ElideRight
                        text: root.results[root.menuFor] ? root.results[root.menuFor].name : ""
                        color: root.pal.text
                        font.family: root.pal.uiFont
                        font.pixelSize: 14
                        font.weight: Font.Medium
                    }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        width: parent.width
                        elide: Text.ElideRight
                        text: root.menuLoading ? "Looking at it…" : root.srcLabel(root.menuSrc, root.menuPkg) + (root.menuRunning ? "   ·   running" : "")
                        color: root.pal.muted
                        font.family: root.pal.uiFont
                        font.pixelSize: 11
                    }
                }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    id: amEsc
                    anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    text: "Esc"
                    color: escMa.containsMouse ? root.pal.text : root.pal.muted
                    font.family: root.pal.uiFont
                    font.pixelSize: 11
                    MouseArea { id: escMa; anchors.fill: parent; anchors.margins: -8; hoverEnabled: true; onClicked: root.closeMenu() }
                }
            }
            ListView {
                id: amList
                anchors { left: parent.left; right: parent.right; top: amHead.bottom; bottom: parent.bottom }
                clip: true
                model: root.menuRows
                currentIndex: root.menuSel
                boundsBehavior: Flickable.StopAtBounds
                onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
                delegate: Item {
                    id: mrow
                    required property var modelData
                    required property int index
                    readonly property bool cur: index === root.menuSel
                    readonly property bool armed: root.menuArm === modelData.id
                    readonly property color tone: modelData.danger ? root.pal.bad : root.pal.accent
                    width: amList.width
                    height: 38
                    Rectangle {
                        anchors { fill: parent; leftMargin: 4; rightMargin: 4 }
                        radius: 12
                        color: mrow.armed ? Qt.alpha(root.pal.bad, 0.22) : (mrow.cur ? Qt.alpha(mrow.tone, 0.14) : "transparent")
                    }
                    Rectangle {
                        visible: mrow.cur
                        anchors { left: parent.left; leftMargin: 6; top: parent.top; bottom: parent.bottom; topMargin: 10; bottomMargin: 10 }
                        width: 3
                        radius: 1.5
                        color: mrow.tone
                    }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        id: mlab
                        anchors { left: parent.left; leftMargin: 20; verticalCenter: parent.verticalCenter }
                        width: mrow.armed ? parent.width - 40 : 190
                        elide: Text.ElideRight
                        text: mrow.armed ? "Press Enter again to " + modelData.label.toLowerCase() : modelData.label
                        color: modelData.danger ? root.pal.bad : root.pal.text
                        font.family: root.pal.uiFont
                        font.pixelSize: 13
                        font.weight: Font.Medium
                    }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        visible: !mrow.armed
                        anchors { left: mlab.right; leftMargin: 10; right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                        elide: Text.ElideRight
                        horizontalAlignment: Text.AlignRight
                        text: modelData.desc
                        color: root.pal.muted
                        font.family: root.pal.uiFont
                        font.pixelSize: 11
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onPositionChanged: m => {
                            var g = mapToItem(root, m.x, m.y)
                            if (Math.abs(g.x - root.hx) > 1 || Math.abs(g.y - root.hy) > 1) { root.hx = g.x; root.hy = g.y; if (root.menuSel !== mrow.index) { root.menuSel = mrow.index; root.menuArm = "" } }
                        }
                        onClicked: root.menuRun(mrow.index)
                    }
                }
            }
        }

        // ---------- install: type  +name  ----------
        ListView {
            id: ilist
            visible: root.mode === "install" && root.instResults.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 2
            model: root.instResults
            currentIndex: root.instSel
            boundsBehavior: Flickable.StopAtBounds
            onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
            delegate: Item {
                id: irow
                required property var modelData
                required property int index
                readonly property bool cur: index === root.instSel
                width: ilist.width
                height: 50
                Rectangle {
                    anchors.fill: parent
                    radius: 14
                    color: irow.cur ? Qt.alpha(root.pal.accent, 0.14) : (ima.containsMouse ? Qt.alpha(root.pal.text, 0.05) : "transparent")
                }
                Rectangle {
                    visible: irow.cur
                    anchors { left: parent.left; leftMargin: 2; top: parent.top; bottom: parent.bottom; topMargin: 11; bottomMargin: 11 }
                    width: 3
                    radius: 1.5
                    color: root.pal.accent
                }
                Column {
                    anchors { left: parent.left; leftMargin: 16; right: tag.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    spacing: 2
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        width: parent.width
                        elide: Text.ElideRight
                        text: irow.modelData.name + (irow.modelData.version ? "   " + irow.modelData.version : "")
                        color: irow.modelData.installed ? root.pal.muted : root.pal.text
                        font.family: root.pal.uiFont
                        font.pixelSize: 14
                        font.weight: Font.Medium
                    }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        width: parent.width
                        elide: Text.ElideRight
                        text: irow.modelData.desc
                        color: root.pal.muted
                        font.family: root.pal.uiFont
                        font.pixelSize: 11
                    }
                }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    id: tag
                    anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    text: irow.modelData.installed ? "Installed" : (irow.modelData.source === "aur" ? "AUR" : (irow.modelData.source === "flatpak" ? "Flathub" : "Repo"))
                    color: irow.modelData.installed ? root.pal.muted : (irow.modelData.source === "aur" ? root.pal.warn : root.pal.accent)
                    font.family: root.pal.uiFont
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
                MouseArea {
                    id: ima
                    anchors.fill: parent
                    hoverEnabled: true
                    onPositionChanged: m => {
                        var g = mapToItem(root, m.x, m.y)
                        if (Math.abs(g.x - root.hx) > 1 || Math.abs(g.y - root.hy) > 1) { root.hx = g.x; root.hy = g.y; root.instSel = irow.index }
                    }
                    onClicked: root.installRow(irow.index)
                }
            }
        }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            visible: root.mode === "install" && root.instResults.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.leftMargin: 10
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            text: root.instArg.length < 2 ? "Type a name to search the repos, the AUR and Flathub"
                : ((root.instBusy || instT.running || root.instFor !== root.instArg) ? "Searching…" : "Nothing found for " + root.instArg)
            color: root.pal.muted
            font.family: root.pal.uiFont
            font.pixelSize: 13
        }

        // ---------- commands ----------
        RoundMask { id: cmdListMask; width: cmdList.width; height: cmdList.height; topRadius: root.pal.rMd; bottomRadius: root.pal.rMd }
        ListView {
            id: cmdList
            visible: root.mode === "cmd"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            layer.enabled: true         // curved edges: the content is cut by cmdListMask (RoundMask.qml), not by a straight line
            layer.effect: MultiEffect { maskEnabled: true; maskSource: cmdListMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
            model: root.cmdResults
            boundsBehavior: Flickable.StopAtBounds
            highlightFollowsCurrentItem: true
            highlightMoveDuration: 150
            onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)

            highlight: Rectangle {
                width: cmdList.width
                height: 46
                radius: root.pal.calm ? root.pal.rMd : 14
                color: root.pal.zen ? Qt.alpha(root.pal.text, 0.07) : Qt.alpha(root.pal.accent, root.pal.calm ? 0.12 : 0.13)
                border.width: root.pal.calm ? 0 : 1
                border.color: root.pal.calm ? root.pal.line : Qt.alpha(root.pal.accent, 0.28)
            }

            delegate: Item {
                id: crow
                required property var modelData
                required property int index
                width: cmdList.width
                height: 46

                property real appear: 0
                opacity: Math.min(1, crow.appear * 1.6)
                transform: Translate { x: (1 - crow.appear) * 22 }
                Component.onCompleted: { if (root.pal && root.pal.motion > 0.05 && !root.wasShown(root.prevCmds, crow.modelData.id)) cEnter.start(); else crow.appear = 1 }
                SequentialAnimation {
                    id: cEnter
                    PauseAnimation { duration: root.stagger ? Math.round((40 + Math.min(crow.index, 14) * 24) * root.speedK) : 0 }
                    NumberAnimation {
                        target: crow; property: "appear"; to: 1
                        duration: Math.max(80, Math.round(380 * root.speedK))
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: root.pal ? root.pal.curveSize : [0.34, 0.8, 0.34, 1, 1, 1]
                    }
                }

                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    id: cg
                    x: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: String.fromCodePoint(crow.modelData.glyph)
                    color: root.pal.zen && !crow.ListView.isCurrentItem ? root.pal.muted : root.pal.accent
                    font.family: root.pal.font
                    font.pixelSize: 18
                }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    id: cname
                    anchors.left: cg.right
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: crow.modelData.name
                    color: root.pal.text
                    font.family: root.pal.uiFont
                    font.pixelSize: 14
                    font.weight: Font.Medium
                }
                Rectangle {
                    id: ccatBadge
                    anchors.left: cname.right
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    height: 18
                    width: ccatTxt.implicitWidth + 12
                    radius: 9
                    color: {
                        var cat = crow.modelData.cat
                        if (root.pal.calm) return "transparent"          // calm: the group is a quiet word, not a coloured badge
                        if (cat === "power") return Qt.alpha(root.pal.accent2, 0.16)
                        if (cat === "tools") return Qt.alpha(root.pal.good || root.pal.accent, 0.16)
                        if (cat === "system") return Qt.alpha(root.pal.warn || root.pal.accent, 0.16)
                        return Qt.alpha(root.pal.accent, 0.12)
                    }
                    border.width: root.pal.calm ? 0 : 1
                    border.color: {
                        var cat = crow.modelData.cat
                        if (cat === "power") return Qt.alpha(root.pal.accent2, 0.35)
                        if (cat === "tools") return Qt.alpha(root.pal.good || root.pal.accent, 0.35)
                        if (cat === "system") return Qt.alpha(root.pal.warn || root.pal.accent, 0.35)
                        return Qt.alpha(root.pal.accent, 0.28)
                    }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        id: ccatTxt
                        anchors.centerIn: parent
                        text: root.pal.calm ? (crow.modelData.cat || "cmd") : (crow.modelData.cat || "cmd").toUpperCase()
                        font.family: root.pal.uiFont
                        font.pixelSize: root.pal.calm ? 11 : 9
                        font.weight: root.pal.calm ? Font.Normal : Font.Medium
                        font.letterSpacing: root.pal.calm ? 0 : 0.6
                        color: {
                            var cat = crow.modelData.cat
                            if (root.pal.calm) return Qt.alpha(root.pal.muted, 0.8)
                            if (cat === "power") return root.pal.accent2
                            if (cat === "tools") return root.pal.good || root.pal.accent
                            if (cat === "system") return root.pal.warn || root.pal.accent
                            return root.pal.accent
                        }
                    }
                }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    // only while a Enter-twice command waits for its confirmation; the description lives behind the info button
                    anchors.right: infoBtn.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.pendingConfirm === crow.modelData.id
                    text: "press Enter again to confirm"
                    color: root.pal.accent2
                    font.family: root.pal.uiFont
                    font.pixelSize: 11
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onPositionChanged: m => {
                        var g = mapToItem(root, m.x, m.y)
                        if (Math.abs(g.x - root.hx) > 1 || Math.abs(g.y - root.hy) > 1) { root.hx = g.x; root.hy = g.y; cmdList.currentIndex = crow.index }
                    }
                    onClicked: root.runCmd(crow.index)
                }
                // thin line where a new group starts (only in the plain, ordered list)
                Rectangle {
                    visible: root.cmdGrouped && crow.index > 0 && root.cmdResults[crow.index - 1] && root.cmdResults[crow.index - 1].cat !== crow.modelData.cat
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.leftMargin: 16; anchors.rightMargin: 16
                    y: 0; height: 1
                    color: root.pal.zen ? root.pal.lineSoft : Qt.alpha(root.pal.accent, 0.22)
                }
                // the favourite star on every command and game (favourites are listed first; Ctrl + F on the selected row does the same)
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    id: favBtn
                    readonly property bool isFav: root.isFav(crow.modelData)
                    visible: isFav || crow.ListView.isCurrentItem
                    anchors.right: infoBtn.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: String.fromCodePoint(isFav ? 0xF04CE : 0xF04D2)
                    color: isFav ? root.pal.accent : (favMa.containsMouse ? root.pal.text : root.pal.muted)
                    font.family: root.pal.font
                    font.pixelSize: 16
                    MouseArea {
                        id: favMa
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { input.forceActiveFocus(); root.toggleFav(crow.index) }     // focus first: the list is rebuilt and this row goes
                    }
                }
                // right-most: the description button
                Rectangle {
                    id: infoBtn
                    // new style: only on the row you are on (the description is there when you want it, not on every line)
                    visible: (crow.modelData.desc || "") !== "" && (!root.pal.zen || crow.ListView.isCurrentItem || openNow)
                    readonly property bool openNow: root.infoIdx === crow.index
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24; height: 24; radius: 12
                    color: openNow ? Qt.alpha(root.pal.accent, 0.25) : (infoMa.containsMouse ? Qt.alpha(root.pal.text, 0.10) : "transparent")
                    border.width: root.pal.zen && !openNow ? 0 : 1
                    border.color: openNow ? Qt.alpha(root.pal.accent, 0.55) : Qt.alpha(root.pal.lineSoft, 0.6)
                    Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        anchors.centerIn: parent
                        text: String.fromCodePoint(0xF02FD)
                        font.family: root.pal.font
                        font.pixelSize: 14
                        color: infoBtn.openNow ? root.pal.accent : root.pal.muted
                    }
                    MouseArea {
                        id: infoMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { root.infoIdx = infoBtn.openNow ? -1 : crow.index; cmdList.currentIndex = crow.index; input.forceActiveFocus() }
                    }
                }
            }
        }

        // ---------- description popup: extends the open menu downwards ----------
        Rectangle {
            id: infoBox
            readonly property var cur: root.infoIdx >= 0 ? root.cmdResults[root.infoIdx] : null
            visible: root.mode === "cmd" && cur !== null
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? height : 0
            height: infoCol.implicitHeight + 24
            radius: 16
            color: root.pal.zen ? root.pal.group : Qt.alpha(root.pal.accent, 0.09)
            border.width: root.pal.bw
            border.color: root.pal.calm ? root.pal.line : Qt.alpha(root.pal.accent, 0.30)
            Column {
                id: infoCol
                anchors.left: parent.left; anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 14
                anchors.topMargin: 12
                spacing: 4
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    width: parent.width
                    text: infoBox.cur ? infoBox.cur.name : ""
                    color: root.pal.text
                    font.family: root.pal.uiFont; font.pixelSize: 13; font.weight: Font.Medium
                    elide: Text.ElideRight
                }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    width: parent.width
                    text: infoBox.cur ? infoBox.cur.desc : ""
                    color: root.pal.muted
                    font.family: root.pal.uiFont; font.pixelSize: 12
                    wrapMode: Text.WordWrap
                    lineHeight: 1.2
                }
            }
        }

        // ---------- calculator ----------
        Rectangle {
            visible: root.mode === "calc"
            Layout.fillWidth: true
            Layout.preferredHeight: 52
            radius: 18
            color: Qt.alpha(root.pal.accent, 0.12)
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                anchors.left: parent.left
                anchors.leftMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                text: root.calcOut.text === "" ? "type an expression, a conversion (5 km in miles) or timer 10m" : ((root.calcOut.bare === true ? "" : "= ") + root.calcOut.text)
                color: root.calcOut.ok ? root.pal.text : root.pal.muted
                font.family: root.pal.uiFont
                font.pixelSize: 22
                font.bold: root.calcOut.ok
            }
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                anchors.right: parent.right
                anchors.rightMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                visible: root.calcOut.ok
                text: root.calcOut.kind === "timer" ? "Enter to start" : "Enter to copy"
                color: root.pal.muted
                font.family: root.pal.uiFont
                font.pixelSize: 11
            }
        }

        // ---------- >ask / >do ----------
        Rectangle {
            visible: root.aiMode
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(64, aiBox.implicitHeight)
            radius: 18
            color: Qt.alpha(root.aiFresh && !root.aiOk && !aiProc.running ? root.pal.warn : root.pal.accent, 0.12)
            Column {
                id: aiBox
                anchors.left: parent.left; anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                leftPadding: 20; rightPadding: 20; topPadding: 14; bottomPadding: 14
                spacing: 6
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    width: aiBox.width - 40
                    wrapMode: Text.Wrap
                    maximumLineCount: 12
                    elide: Text.ElideRight
                    text: aiProc.running ? (root.mode === "ask" ? "Thinking…" : "Working it out…")
                        : (root.aiFresh && root.aiText !== "" ? root.aiText
                        : (root.aiArg === "" ? (root.mode === "ask" ? "type a question, e.g. how many grams in a cup of flour" : "say what to do, e.g. move this window to workspace 3")
                        : (root.mode === "ask" ? "Enter asks your local AI" : "Enter does it")))
                    color: root.aiFresh && root.aiText !== "" && !aiProc.running ? (root.aiOk ? root.pal.text : root.pal.warn) : root.pal.muted
                    font.family: root.pal.uiFont
                    font.pixelSize: root.aiFresh && root.aiText !== "" && !aiProc.running ? 16 : 15
                    lineHeight: 1.15
                }
            }
        }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            visible: root.aiMode
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredHeight: 16
            text: root.mode === "ask" ? (root.aiFresh && root.aiOk && root.aiText !== "" && !aiProc.running
                                         ? (root.aiOpen ? (root.aiOpen.settings ? "⏎ takes you there in Settings   ·   esc closes" : "⏎ runs it   ·   esc closes") : "⏎ copies the answer   ·   esc closes")
                                         : "⏎ asks   ·   ask about anything, or how to change something in Halcyon   ·   nothing leaves this computer")
                                      : (root.aiConfirm && root.aiFresh ? "⏎ again to do it   ·   esc cancels" : "⏎ does it   ·   clear phrases work without the AI")
            color: root.pal.muted
            font.family: root.pal.uiFont
            font.pixelSize: 10
        }

        // ---------- footer hints ----------
        CatTabs {
            visible: root.pal.zen && root.mode === "cmd"
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredHeight: 22
        }
        // the new style: one quiet line, as in the prototype
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            visible: false && root.pal.zen && root.mode !== "calc" && root.mode !== "cmd" && !root.aiMode && !(root.glass && root.gridMode)
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredHeight: 16
            text: "Enter to open   ·   > commands   ·   = calculate   ·   . all apps"
            color: root.pal.muted
            font.family: root.pal.uiFont
            font.pixelSize: 11
        }
        Row {
            visible: false && !root.pal.zen && root.mode !== "calc" && !root.aiMode && !(root.glass && root.gridMode)
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredHeight: 16
            spacing: 20
            Repeater {
                model: root.mode === "cmd"
                    ? (root.cmdTucked > 0 ? [["↑↓", "move"], ["⏎", "run"], [">.", "all " + (root.cmdTucked + root.cmdResults.length) + " commands"]]
                                                              : [["↑↓", "move"], ["⏎", "run"], ["esc", "close"]])
                    : [["↑↓", "history"], ["←→", "cursor"], ["tab", "move"], ["⏎", "open"], [".", "all apps"], [">", "commands"], ["=", "calc"]]
                delegate: Row {
                    required property var modelData
                    spacing: 4
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        text: modelData[0]
                        color: root.pal.accent
                        font.family: root.pal.uiFont
                        font.pixelSize: 10
                        font.weight: Font.Medium
                    }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        text: modelData[1]
                        color: root.pal.muted
                        font.family: root.pal.uiFont
                        font.pixelSize: 10
                    }
                }
            }
        }
    }
}
