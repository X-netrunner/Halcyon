import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd
import "LoginLayouts.js" as LL

// Halcyon's login screen (a greetd greeter). Installed by scripts/halcyon-greeter.sh, started by greetd as
//     cage -s -d -- quickshell -p /usr/local/share/halcyon-greeter
// It is the lock screen's twin: the same layout, sizes, fonts, colours, the same constellation art (Backdrop / ModeArt / BarStars are the
// island's own files, copied here by the installer) and the same password pill. The island writes everything it needs to look the same
// (palette, fonts, sizes, your picture's constellation, the lock screen's background settings) to ~/.cache/island/greeter-look.json;
// `halcyon-greeter.sh sync` copies it to /var/lib/halcyon-greeter/theme.json, which this greeter reads.
//
//   security   it runs as the unprivileged `greeter` user and never reads your home. Users come from `getent`, sessions from the
//              root-owned /usr/share/wayland-sessions. theme.json (yours) only DECORATES: it cannot name a user, a session or a
//              command, and pictures load only from the greeter's own data folder.
//   keys       type the password, Enter logs in, Left / Right (empty box) change user, Tab / Shift+Tab change session, Esc clears,
//              Ctrl+Space shows / hides what you typed (it hides again by itself when you press Enter)
//   fingerprint  only when /etc/pam.d/greetd lists pam_fprintd (halcyon-greeter.sh fingerprint on). The greeter then starts the PAM
//              check by itself, shows PAM's own messages ("place your finger"), and the password stays the fallback. Enter on an
//              empty box starts the reader again. PAM decides everything; the greeter never sees a fingerprint.
//   caps lock  noticed from the letters you type (the greeter cannot read the LED); a warning shows under the box
//   keyboard   the layouts cage was started with (XKB_DEFAULT_LAYOUT in /etc/greetd/config.toml) are listed bottom left
//   switch     bottom left: "Switch user" and the session (desktop) chip open a list to pick from, like the lock screen's Switch user
//   no widgets the Widget builder's widgets exist on the lock screen only
//   try it     scripts/halcyon-greeter.sh preview   (a window in your desktop, nothing is logged in; the password is "preview")
//   safety     a crash is restarted by greetd; Ctrl+Alt+F2 is always a plain text login
FloatingWindow {
    id: win
    visible: true
    title: "Halcyon login"
    color: pal.bg

    readonly property bool preview: Quickshell.env("HALCYON_GREETER_PREVIEW") === "1"
    readonly property string dir: Quickshell.env("HALCYON_GREETER_DIR") || "/var/lib/halcyon-greeter"

    // ---------------------------------------------------------------- the look (a stand-in for the island's Pal, filled from theme.json)
    QtObject {
        id: pal
        property bool zen: true
        property bool calm: true
        property bool solid: false
        property color bg: "#14161f"
        property color surface: "#1e2130"
        property color accent: "#9aa9d4"
        property color accent2: "#c2add8"
        property color text: "#dcdde8"
        property color muted: "#9496a8"
        // the grey family: text and muted at fixed strengths. Use these, not a one-off Qt.alpha.
        readonly property color wash1: Qt.alpha(text, 0.05)
        readonly property color wash2: Qt.alpha(text, 0.08)
        readonly property color wash0: Qt.alpha(text, 0)
        readonly property color wash3: Qt.alpha(text, 0.16)
        readonly property color wash4: Qt.alpha(text, 0.24)
        readonly property color textFaint: Qt.alpha(text, 0.36)
        readonly property color textDim: Qt.alpha(text, 0.52)
        readonly property color textSoft: Qt.alpha(text, 0.74)
        readonly property color mutedFaint: Qt.alpha(muted, 0.5)
        readonly property color mutedSoft: Qt.alpha(muted, 0.72)
        readonly property color mutedHi: Qt.alpha(muted, 0.9)
        property color bad: "#e58a8a"
        property color boxFill: "#08ffffff"
        property color line: "#11ffffff"
        property color lineFocus: "#8c9aa9d4"
        property color ringFill: "#e61e2130"
        property string uiFont: "sans-serif"
        property string serifFont: "serif"       // the new login layouts: the clock
        property string mono: "monospace"        // the new login layouts: small captions
        property int tCap: 12
        property int tBody: 13
        property int tTitle: 18
        property int tDisplay: 24
        property int dFast: 140
        readonly property int dMed: Math.round(240 * motion)
        readonly property var curve: [0.34, 0.8, 0.34, 1, 1, 1]
        property real motion: 1
        property real decor: 0.35
        property real starSlow: 1
        property real growth: 0
        property bool growthOn: true
        property int artQuality: 2
        property int artFps: 0
        property bool gpuLines: true
    }
    readonly property var look: pal
    // the lock screen's own settings, plus the greeter's small switches (Settings > Login screen)
    property bool optStars: true          // the constellation: the SAME switch as the lock screen's (opt.starsLock)
    property bool optAvatar: true
    property bool optClock: true
    property bool optSeconds: false
    property bool optPower: true
    property bool optSession: true
    property bool optBattery: false
    property bool optWifi: false
    // the login layout (classic = the look from before). Only DECORATION comes from theme.json: a layout name from a fixed list, switches and two numbers.
    property string layoutId: "classic"
    readonly property bool classic: layoutId === "classic"
    property var loginParts: ({})         // { clock, date, avatar, session, power, wifi, battery, keyboard, fingerprint }: booleans, nothing else
    property var loginItems: []           // the layout "custom" (Your own): the pieces, cleaned again by LoginLayouts.js cleanItems() (real kinds, clamped numbers, one password box)
    function customHas(kind) { return layoutId === "custom" && LL.hasKind(loginItems, kind) }
    property real clockScale: 1.0         // 0.6 .. 1.5
    property var glanceOpt: ({ style: "centre", chips: "chips", power: "bar", clock: "stacked", media: false, notes: false, rest: 25, message: "" })
    property real dimLook: -1             // -1: the layout's own dimming
    property bool clock24: true
    property int flyCount: 0
    property int flyLoop: 150000
    property string sysmode: ""
    property string sysPosPref: "auto"    // Login builder > Look > Sysmode tag; "auto" = the spot that is free in this style
    readonly property string sysPos: sysPosPref !== "auto" ? sysPosPref : ({ classic: "bottom", hearth: "top-left", ledger: "top", glance: "bottom", custom: "bottom" })[layoutId] || "bottom"
    property bool profileStars: true
    property var starData: null
    property string lookName: ""          // the display name of the user who synced (profile name), shown for that user
    property string lookUser: ""
    property string wallpaper: ""
    property string bgMode: "solid"       // solid | wallpaper | sky: the lock screen's background (sky = the same drifting stars)
    property real blurRadius: 40
    property real tint: 0.55

    property var users: []            // [{ name, full }]
    property var sessions: []         // [{ name, exec, desk, id }]
    property var avatars: ({})        // { name: path }, checked by okPath()
    property int userIdx: 0
    property int sessIdx: 0
    property string lastUser: ""
    property string lastSession: ""
    property bool fpFeature: false        // /etc/pam.d/greetd has pam_fprintd (read by features.sh, root-owned)
    property bool scanning: false         // a PAM session is open and the fingerprint reader is listening
    property bool awaiting: false         // PAM asked a question (the password, or the next question of a chain) and waits for the answer
    property string layouts: ""           // the keyboard layouts the login screen has, "us,de"
    property string kbToggle: ""          // the key that switches between them, "Alt+Shift"
    property bool capsOn: false
    property bool reveal: false           // show what was typed instead of dots (Ctrl+Space or the "show" button)
    property string powerAsk: ""          // Restart / Shut down ask once more before they act

    function okPath(p) {      // pictures only from the greeter's data folder (or AccountsService's icons), never anywhere else
        if (typeof p !== "string" || p === "" || p.indexOf("..") >= 0) return false
        return p.indexOf(win.dir + "/") === 0 || p.indexOf("/var/lib/AccountsService/icons/") === 0
    }
    function fileUrl(p) { return "file://" + encodeURI(p).replace(/#/g, "%23").replace(/\?/g, "%3F") }

    FileView { id: themeFile; path: win.dir + "/theme.json"; blockLoading: true }
    FileView { id: lastFile;  path: win.dir + "/state/last.json"; blockLoading: true }

    function loadTheme() {
        var j = {}
        try { j = JSON.parse(themeFile.text()) } catch (e) { j = {} }
        var L = (j.look && typeof j.look === "object") ? j.look : {}
        var cols = ["bg", "surface", "accent", "accent2", "text", "muted", "bad", "boxFill", "line", "lineFocus", "ringFill"]
        var hex = function (v) { return typeof v === "string" && /^#[0-9A-Fa-f]{6,8}$/.test(v) }
        // the lock screen's own look first; the wallpaper palette (top level of theme.json) until the island has written that look
        for (var i = 0; i < cols.length; i++) {
            if (hex(L[cols[i]])) pal[cols[i]] = L[cols[i]]
            else if (hex(j[cols[i]])) pal[cols[i]] = j[cols[i]]
        }
        var bools = ["zen", "calm", "solid", "growthOn", "gpuLines"]
        for (var b = 0; b < bools.length; b++) if (typeof L[bools[b]] === "boolean") pal[bools[b]] = L[bools[b]]
        var nums = ["tCap", "tBody", "tTitle", "tDisplay", "motion", "decor", "starSlow", "growth", "artQuality", "artFps"]
        for (var n = 0; n < nums.length; n++) if (typeof L[nums[n]] === "number" && isFinite(L[nums[n]])) pal[nums[n]] = L[nums[n]]
        if (typeof j.font === "string" && j.font !== "") pal.uiFont = j.font
        var fam = function (v) { return typeof v === "string" && /^[^\x00-\x1f"\\]{1,80}$/.test(v) }
        if (fam(j.serifFont)) pal.serifFont = j.serifFont
        if (fam(j.monoFont)) pal.mono = j.monoFont
        // the island's wallpaper background (lock screen settings); sky / solid = the plain theme colour
        if (okPath(j.wallpaper)) wallpaper = j.wallpaper
        if (j.bgMode === "solid" || j.bgMode === "wallpaper" || j.bgMode === "sky") bgMode = j.bgMode
        if (typeof j.blur === "number") blurRadius = Math.max(4, Math.min(64, j.blur))
        if (typeof j.tint === "number") tint = Math.max(0, Math.min(0.95, j.tint))
        var sw = { stars: "optStars", avatar: "optAvatar", clock: "optClock", seconds: "optSeconds", power: "optPower", session: "optSession", battery: "optBattery", wifi: "optWifi" }
        for (var k in sw) if (typeof j[k] === "boolean") win[sw[k]] = j[k]
        loadLogin(j)
        if (typeof L.flyCount === "number") flyCount = Math.max(0, Math.min(40, Math.round(L.flyCount)))
        if (typeof L.flyLoop === "number" && L.flyLoop > 1000) flyLoop = L.flyLoop
        if (typeof L.sysmode === "string" && /^[a-z-]{0,20}$/.test(L.sysmode)) sysmode = L.sysmode
        if (typeof L.profileStars === "boolean") profileStars = L.profileStars
        if (L.starData && typeof L.starData === "object" && L.starData.stars) starData = L.starData
        if (typeof L.name === "string") lookName = L.name.slice(0, 60)
        if (typeof L.user === "string") lookUser = L.user
        if (j.avatars && typeof j.avatars === "object") avatars = j.avatars
        var l = {}
        try { l = JSON.parse(lastFile.text()) } catch (e2) { l = {} }
        lastUser = typeof l.user === "string" ? l.user : ""; lastSession = typeof l.session === "string" ? l.session : ""
    }
    // every key of the password box, for the classic box and the new layouts' box alike
    function handleKey(event) {
        // Caps Lock: the LED cannot be read here, so it is noticed from the letters: a capital without Shift (or a small letter with it)
        if (event.key === Qt.Key_CapsLock) win.capsOn = !win.capsOn
        else if (event.text.length === 1 && event.text.toLowerCase() !== event.text.toUpperCase())
            win.capsOn = (event.text === event.text.toUpperCase()) !== ((event.modifiers & Qt.ShiftModifier) !== 0)
        if (event.key === Qt.Key_Space && (event.modifiers & Qt.ControlModifier)) { win.reveal = !win.reveal; event.accepted = true }
        else if (event.key === Qt.Key_Escape) { if (win.menu !== "") win.menu = ""; else if (win.powerAsk !== "") win.powerAsk = ""; else { win.buffer = ""; win.failure = ""; win.reveal = false } event.accepted = true }
        else if (event.key === Qt.Key_Backtab) { win.cycleSession(-1); event.accepted = true }
        else if (event.key === Qt.Key_Tab) { win.cycleSession(1); event.accepted = true }
        else if (win.buffer.length === 0 && event.key === Qt.Key_Left) { win.cycleUser(-1); event.accepted = true }
        else if (win.buffer.length === 0 && event.key === Qt.Key_Right) { win.cycleUser(1); event.accepted = true }
        if (win.layoutId === "ledger" && win.loginParts.power !== false && (event.key === Qt.Key_F1 || event.key === Qt.Key_F2 || event.key === Qt.Key_F3)) {
            win.powerDo(event.key === Qt.Key_F1 ? "Sleep" : (event.key === Qt.Key_F2 ? "Restart" : "Shut down")); event.accepted = true
        }
    }
    // The login layout: a name from a FIXED list, nine on/off switches and two numbers. Anything else in theme.json is ignored. theme.json can
    // decorate, it can never name a user, a session, a command or a path (those come from users.sh / sessions.sh / the fixed power table).
    readonly property var layoutNames: ["classic", "hearth", "ledger", "glance", "custom"]
    readonly property var partNames: ["clock", "date", "avatar", "session", "power", "wifi", "battery", "keyboard", "fingerprint"]
    function loadLogin(j) {
        var lay = typeof j.loginLayout === "string" ? j.loginLayout : "classic"
        if (win.preview && /^[a-z]{1,16}$/.test(Quickshell.env("HALCYON_GREETER_LAYOUT") || "")) lay = Quickshell.env("HALCYON_GREETER_LAYOUT")   // only to try a layout in the preview
        layoutId = layoutNames.indexOf(lay) >= 0 ? lay : "classic"
        // start from the older switches (Settings > Login screen), then the parts theme.json names (booleans only)
        var p = { clock: optClock, date: true, avatar: optAvatar, session: optSession, power: optPower, wifi: optWifi, battery: optBattery, keyboard: true, fingerprint: true }
        var jp = (j.loginParts && typeof j.loginParts === "object") ? j.loginParts : {}
        for (var i = 0; i < partNames.length; i++) if (typeof jp[partNames[i]] === "boolean") p[partNames[i]] = jp[partNames[i]]
        if (layoutId === "custom") for (var q = 0; q < partNames.length; q++) p[partNames[q]] = true     // in "Your own" a piece is there when its item is
        loginParts = p
        loginItems = layoutId === "custom" ? LL.cleanItems(j.loginItems, false) : []
        var lk = (j.loginLook && typeof j.loginLook === "object") ? j.loginLook : {}
        var gj = (j.loginGlance && typeof j.loginGlance === "object") ? j.loginGlance : {}
        glanceOpt = {
            style: ["centre", "split", "minimal"].indexOf(gj.style) >= 0 ? gj.style : "centre",
            chips: gj.chips === "icons" ? "icons" : "chips",
            power: ["bar", "round", "off"].indexOf(gj.power) >= 0 ? gj.power : "bar",
            clock: gj.clock === "inline" ? "inline" : "stacked",
            media: false, notes: false,
            rest: (typeof gj.rest === "number" && isFinite(gj.rest)) ? Math.max(5, Math.min(120, Math.round(gj.rest))) : 25,
            message: typeof gj.message === "string" ? gj.message.replace(/[\u0000-\u001f\u007f<>\\]/g, "").slice(0, 60) : ""
        }
        if (typeof lk.clockScale === "number" && isFinite(lk.clockScale)) clockScale = Math.max(0.6, Math.min(1.5, lk.clockScale))
        if (typeof lk.dim === "number" && isFinite(lk.dim)) dimLook = lk.dim < 0 ? -1 : Math.min(0.9, lk.dim)
        if (typeof lk.clock24 === "boolean") clock24 = lk.clock24
        if (typeof lk.sysPos === "string" && ["auto", "bottom", "top", "top-left", "top-right", "bottom-left", "bottom-right", "off"].indexOf(lk.sysPos) >= 0) sysPosPref = lk.sysPos
    }
    function focusInput() { if (classic) input.forceActiveFocus(); else loginLayer.focusInput() }
    function sessMatch(s, key) { return key !== "" && (s.id === key || s.name === key) }   // the state file holds the desktop id; older ones the name
    function pickLast() {
        for (var u = 0; u < users.length; u++) if (users[u].name === lastUser) userIdx = u
        for (var s = 0; s < sessions.length; s++) if (sessMatch(sessions[s], lastSession)) sessIdx = s
    }
    Component.onCompleted: { loadTheme(); appearAnim.start(); win.focusInput() }

    Process {
        id: usersP
        running: true
        command: ["sh", Quickshell.shellPath("users.sh")]
        stdout: StdioCollector {
            onStreamFinished: {
                var out = [], L = text.split("\n")
                for (var i = 0; i < L.length; i++) {
                    var f = L[i].split("\t")
                    if (f[0] && /^[A-Za-z0-9_.-]+$/.test(f[0])) out.push({ name: f[0], full: f[1] || "" })
                }
                if (out.length === 0 && win.lastUser !== "") out.push({ name: win.lastUser, full: "" })
                win.users = out; win.pickLast(); win.maybeScan()
            }
        }
    }
    Process {
        id: sessP
        running: true
        command: ["sh", Quickshell.shellPath("sessions.sh")]
        stdout: StdioCollector {
            onStreamFinished: {
                var out = [], L = text.split("\n")
                for (var i = 0; i < L.length; i++) {
                    var f = L[i].split("\t")
                    if (f[0] && f[1]) out.push({ name: f[0], exec: f[1], desk: /^[A-Za-z0-9_.;:-]*$/.test(f[2] || "") ? (f[2] || "") : "",
                                                 id: /^[A-Za-z0-9_.@-]+$/.test(f[3] || "") ? f[3] : "" })
                }
                out.sort(function (a, b) { return (a.name === "Halcyon" ? 0 : 1) - (b.name === "Halcyon" ? 0 : 1) || (a.name < b.name ? -1 : 1) })
                if (out.length === 0) out.push({ name: "Halcyon", exec: "/usr/local/bin/start-halcyon", desk: "Hyprland", id: "halcyon" })
                win.sessions = out; win.pickLast()
            }
        }
    }

    Process {
        id: featP
        running: true
        command: ["sh", Quickshell.shellPath("features.sh")]
        stdout: StdioCollector {
            onStreamFinished: {
                var L = text.split("\n")
                for (var i = 0; i < L.length; i++) {
                    var f = L[i].split("\t")
                    if (f[0] === "fingerprint" && f[1] === "1") win.fpFeature = true
                    else if (f[0] === "layouts" && /^[A-Za-z0-9_,-]{1,80}$/.test(f[1] || "")) win.layouts = f[1]
                    else if (f[0] === "kbtoggle" && /^[A-Za-z0-9_+ ,-]{1,40}$/.test(f[1] || "")) win.kbToggle = f[1]
                }
                if (win.preview && Quickshell.env("HALCYON_GREETER_FP") === "1") win.fpFeature = true    // try the fingerprint look in the preview
                win.maybeScan()
            }
        }
    }

    readonly property var curUser: users.length > 0 ? users[userIdx] : ({ name: "", full: "" })
    readonly property string shownName: (curUser.name === lookUser && lookName !== "") ? lookName : (curUser.full && curUser.full !== "" ? curUser.full : curUser.name)
    readonly property string curAvatar: (avatars && okPath(avatars[curUser.name])) ? avatars[curUser.name] : ""
    readonly property var curSess: sessions.length > 0 ? sessions[sessIdx] : ({ name: "Halcyon", exec: "/usr/local/bin/start-halcyon", desk: "Hyprland", id: "halcyon" })
    function avatarOf(name) { return (avatars && okPath(avatars[name])) ? avatars[name] : "" }
    function nameOf(u) { return (u.name === lookUser && lookName !== "") ? lookName : (u.full && u.full !== "" ? u.full : u.name) }

    // ---------------------------------------------------------------- login state
    property bool busy: false
    property string failure: ""
    property string notice: ""          // a message from PAM (for example a second prompt)
    property string pending: ""
    property string buffer: ""
    property int fails: 0
    property real waitUntil: 0
    property int shakeTick: 0
    property int kickTick: 0
    property real energy: 0
    property bool leaving: false
    property real exitT: 0
    function kick(strong) { energy = strong ? 1.0 : 0.65; kickTick++; energyDecay.restart() }
    NumberAnimation { id: energyDecay; target: win; property: "energy"; to: 0; duration: 1100; easing.type: Easing.OutCubic }

    function resetAuth() {          // drop a half-finished PAM conversation: nothing is kept waiting for a password
        pending = ""; notice = ""; busy = false; buffer = ""; scanning = false; awaiting = false
        if (!win.preview && Greetd.state !== GreetdState.Inactive) Greetd.cancelSession()
    }
    // Changing the user or the desktop turns the old one away and the new one in, like a card stepping round in the wallpaper
    // gallery: `spin` runs 1 -> 0 on every change, spinDir (+1 / -1) is the side it comes from (the arrow you pressed).
    property real spin: 0              // the user: the picture, the name
    property int spinDir: 1
    property real sspin: 0             // the desktop (session): its chip
    property int sdir: 1
    NumberAnimation { id: spinAnim; target: win; property: "spin"; from: 1; to: 0; duration: 420; easing.type: Easing.OutCubic }
    NumberAnimation { id: sspinAnim; target: win; property: "sspin"; from: 1; to: 0; duration: 360; easing.type: Easing.OutCubic }
    function spinUser(d) { spinDir = d >= 0 ? 1 : -1; if (pal.motion > 0.05) spinAnim.restart() }
    function spinSession(d) { sdir = d >= 0 ? 1 : -1; if (pal.motion > 0.05) sspinAnim.restart() }
    function cycleUser(d) {
        if (users.length < 2 || busy || leaving) return
        resetAuth(); userIdx = (userIdx + d + users.length) % users.length
        spinUser(d)
        failure = ""; kick(false)
        for (var s = 0; s < sessions.length; s++) if (sessMatch(sessions[s], lastSession) && curUser.name === lastUser) sessIdx = s
        maybeScan()
    }
    function cycleSession(d) { if (sessions.length > 1) { sessIdx = (sessIdx + d + sessions.length) % sessions.length; spinSession(d) } }

    function startScan() {          // open the PAM check and let the fingerprint reader listen; the password stays the fallback
        if (!fpFeature || busy || leaving || scanning || curUser.name === "") return
        scanning = true; awaiting = false; pending = ""; notice = ""
        if (win.preview) { notice = "Touch the fingerprint reader (preview)"; fpDemo.restart(); return }
        if (Greetd.state !== GreetdState.Inactive) Greetd.cancelSession()
        Greetd.createSession(curUser.name)
        idleT.restart()
    }
    function maybeScan() {          // on its own at start and whenever the user changes (never in the preview, never during a slow-down)
        if (win.preview || !fpFeature || scanning || awaiting || busy || leaving || users.length === 0 || Date.now() < waitUntil) return
        startScan()
    }
    Timer { id: fpDemo; interval: 1500; onTriggered: if (win.scanning) { win.scanning = false; win.notice = "Fingerprint accepted (preview)"; win.startLeave() } }
    function abortLeave() { leaving = false; exitAnim.stop(); exitT = 0 }      // the session did not start: the login screen comes back

    function submit() {
        if (busy || leaving) return
        if (Date.now() < waitUntil) { buffer = ""; shakeTick++; return }
        var pw = buffer
        if (pw === "" && !(awaiting && notice !== "")) {
            // an empty Enter asks for the fingerprint reader (when it is set up); otherwise there is nothing to send
            if (fpFeature && !scanning && !awaiting) startScan()
            return
        }
        if (curUser.name === "") { failure = "No user to log in. Check the accounts on this computer"; shakeTick++; return }
        reveal = false
        if (win.preview) {
            buffer = ""
            if (pw === "preview") startLeave(); else wrong("Wrong password (preview: type \"preview\")")
            return
        }
        failure = ""
        // an answer to a question PAM waits on (the password, or the next question of a chain such as a token): the session exists already
        if (awaiting && Greetd.state === GreetdState.Authenticating) { busy = true; awaiting = false; notice = ""; buffer = ""; Greetd.respond(pw); idleT.restart(); return }
        // typed while the fingerprint reader still listens: keep that PAM session, the password goes in when PAM asks for it
        if (scanning && Greetd.state === GreetdState.Authenticating) { busy = true; pending = pw; buffer = ""; idleT.restart(); return }
        busy = true
        scanning = false; awaiting = false
        pending = pw
        buffer = ""                 // the password lives only in `pending` until PAM asks for it
        if (Greetd.state !== GreetdState.Inactive) Greetd.cancelSession()
        Greetd.createSession(curUser.name)
        idleT.restart()
    }
    function wrong(msg) {
        busy = false; pending = ""; scanning = false; awaiting = false; fails++
        failure = msg; shakeTick++; kick(true)
        if (fails >= 3) {      // 3 misses -> 2 s, 4 -> 4 s ... capped at 30 s (greetd and pam_faillock apply their own limits as well)
            var secs = Math.min(30, Math.pow(2, fails - 2))
            waitUntil = Date.now() + secs * 1000
            cooldownT.restart()
        }
    }
    function startLeave() { leaving = true; exitAnim.start(); launchT.restart() }
    Timer {
        id: cooldownT
        interval: 250; repeat: true
        onTriggered: {
            var left = Math.ceil((win.waitUntil - Date.now()) / 1000)
            if (left <= 0) { win.failure = ""; stop() } else win.failure = "Too many attempts. Wait " + left + " s"
        }
    }
    // a conversation nobody answers is cancelled after a minute
    Timer { id: idleT; interval: 60000; onTriggered: if (!win.leaving) { var quiet = !win.busy; win.resetAuth(); if (!quiet) win.failure = "Sign-in timed out. Try again" } }   // an idle fingerprint wait / password prompt ends quietly
    NumberAnimation { id: exitAnim; target: win; property: "exitT"; from: 0; to: 1; duration: 450; easing.type: Easing.InOutCubic }
    Timer {
        id: launchT
        interval: 380
        onTriggered: {
            if (win.preview) { Qt.quit(); return }
            // the desktop's own names, so Plasma, GNOME, Hyprland ... start as themselves (from the root-owned session file)
            var env = ["XDG_SESSION_TYPE=wayland", "HALCYON_FROM_GREETER=1"]
            if (win.curSess.desk) env.push("XDG_CURRENT_DESKTOP=" + win.curSess.desk.replace(/;+$/, "").replace(/;/g, ":"))
            if (win.curSess.id) env.push("XDG_SESSION_DESKTOP=" + win.curSess.id)
            // greetd runs "exec $@" through a shell with $@ UNQUOTED: each argument is split at spaces and its quotes are not re-read.
            // So only plain words go over: the installed wrapper (root-owned, it logs to ~/.cache/island/greeter-session.log and
            // ends with the exit code), then the session's Exec split at whitespace. Never put a script or `sh -c "..."` in one argument.
            var words = String(win.curSess.exec).trim().split(/\s+/).filter(function (w) { return w !== "" })
            if (words.length === 0) { win.failure = "This session cannot start. Pick another one"; win.abortLeave(); win.busy = false; return }
            Greetd.launch(["/usr/local/share/halcyon-greeter/halcyon-session"].concat(words), env, true)
        }
    }

    Connections {
        target: Greetd
        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (responseRequired) {
                if (win.pending !== "") { var p = win.pending; win.pending = ""; win.scanning = false; win.awaiting = false; Greetd.respond(p) }
                else if (win.scanning || /pass(word|phrase)?\s*[:\uFF1A]?\s*$/i.test(message)) {
                    // the password question (the fingerprint reader gave up, or none is set up): the next Enter answers it
                    win.scanning = false; win.awaiting = true; win.busy = false; win.notice = ""; idleT.restart()
                } else { win.busy = false; win.awaiting = true; win.notice = message; idleT.restart() }      // another question: shown under the name, the next Enter answers it
            } else if (error) win.failure = message
            else win.notice = message
        }
        function onAuthFailure(message) {
            idleT.stop()
            win.wrong("Wrong password")
            if (Greetd.state !== GreetdState.Inactive) Greetd.cancelSession()
        }
        function onReadyToLaunch() {
            idleT.stop(); win.scanning = false; win.awaiting = false
            // remember the choice (the greeter user owns state/); only names, no secrets
            Quickshell.execDetached(["sh", "-c", "printf '{\"user\":\"%s\",\"session\":\"%s\"}\\n' \"$1\" \"$2\" > \"$3/state/last.json\"",
                                     "sh", win.curUser.name, (win.curSess.id !== "" ? win.curSess.id : win.curSess.name).replace(/[^A-Za-z0-9 _.@-]/g, ""), win.dir])
            win.startLeave()
        }
        function onError(error) {
            idleT.stop(); win.busy = false; win.pending = ""; win.scanning = false; win.awaiting = false; win.failure = "Login service failed. Try again"
            if (win.leaving) win.abortLeave()      // greetd refused the launch: do not stay on the blank screen
        }
    }

    SystemClock { id: clock; precision: win.optSeconds ? SystemClock.Seconds : SystemClock.Minutes }
    property real appear: 0
    NumberAnimation { id: appearAnim; target: win; property: "appear"; from: 0; to: 1; duration: 1100; easing.type: Easing.OutCubic }

    // ---------------------------------------------------------------- blurred wallpaper (when the lock screen is set to wallpaper), else the plain theme colour
    Item {
        id: wallBox
        anchors.fill: parent
        readonly property bool ready: win.bgMode === "wallpaper" && win.wallpaper !== "" && wall.status === Image.Ready
        property real fadeIn: ready ? 1 : 0
        Behavior on fadeIn { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
        visible: fadeIn > 0.001
        opacity: win.appear * fadeIn
        layer.enabled: ready
        Image {
            id: wall
            anchors.fill: parent
            visible: false
            asynchronous: true
            cache: false
            fillMode: Image.PreserveAspectCrop
            source: win.bgMode === "wallpaper" && win.wallpaper !== "" && win.width > 0 ? win.fileUrl(win.wallpaper) : ""
            sourceSize: Qt.size(Math.max(1, Math.round(win.width)), Math.max(1, Math.round(win.height)))
        }
        MultiEffect {
            anchors.fill: parent
            source: wall
            visible: wall.status === Image.Ready
            autoPaddingEnabled: false
            blurEnabled: true
            blurMax: Math.max(4, Math.min(64, Math.round(win.blurRadius)))
            blur: 1.0
        }
        Rectangle { anchors.fill: parent; color: pal.bg; opacity: win.tint }
    }

    // ---------------------------------------------------------------- the lock screen's "Halcyon sky" background (its own LiveSky.qml, stars only)
    Loader {
        anchors.fill: parent
        active: win.bgMode === "sky"
        opacity: win.appear * (1 - win.exitT)
        sourceComponent: LiveSky { pal: pal; showMark: false }
    }

    // ---------------------------------------------------------------- constellation: the lock screen's own Backdrop (your picture as stars, the flagship art, drifting dots) and flying stars
    Backdrop {
        visible: win.optStars
        anchors.fill: parent
        pal: pal
        mode: win.sysmode
        avatarStars: win.starData
        profileStars: win.profileStars
        dots: 34
        artStrength: 0.9
        artFit: 0.78
        energy: win.energy
        opacity: win.appear * (1 - win.exitT)
    }
    BarStars {
        anchors.fill: parent
        anchors.margins: 24
        pal: pal
        count: win.flyCount
        loopMs: win.flyLoop
        sizeScale: 1.5
        active: true
        visible: win.optStars && win.flyCount > 0
        opacity: win.appear * (1 - win.exitT)
    }
    // any mouse movement / click hands keyboard focus to the password box
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        onPositionChanged: win.focusInput()
        onPressed: { win.menu = ""; win.focusInput() }
    }

    // ---------------------------------------------------------------- the new layouts (hearth / ledger / custom): LoginLayer.qml + LoginState.qml,
    // the SAME files the lock screen and the builder use. The classic items below stay as they were and hide while a new layout is on.
    readonly property string greeting: { var h = clock.date.getHours(); return h < 5 ? "Good night" : (h < 12 ? "Good morning" : (h < 18 ? "Good afternoon" : "Good evening")) }
    readonly property var userModel: {
        var o = []
        for (var i = 0; i < users.length; i++) {
            var u = users[i], lb = nameOf(u)
            o.push({ name: u.name, label: lb, sub: (u.full && u.full !== "" && u.full !== lb) ? u.name : (lb !== u.name ? u.name : ""), avatar: avatarOf(u.name) })
        }
        return o
    }
    readonly property var menuList: {
        var o = []
        if (menu === "user") for (var i = 0; i < userModel.length; i++) o.push({ label: userModel[i].label, sub: userModel[i].sub, showPic: true, initial: (userModel[i].label || "?").charAt(0).toUpperCase(), current: i === userIdx })
        else if (menu === "session") for (var k = 0; k < sessions.length; k++) o.push({ label: sessions[k].name, sub: "", showPic: false, current: k === sessIdx })
        return o
    }
    LoginState {
        id: ls
        pal: pal
        layout: win.layoutId
        parts: win.loginParts
        items: win.loginItems
        clockScale: win.clockScale
        glance: win.glanceOpt
        dim: win.dimLook >= 0 ? win.dimLook : ({ hearth: 0.15, ledger: 0.45, glance: 0.2, custom: 0.1 })[win.layoutId] || 0
        now: clock.date
        seconds: win.optSeconds
        clock24: win.clock24
        appear: win.appear; exitT: win.exitT; energy: win.energy; kickTick: win.kickTick; shakeTick: win.shakeTick
        spin: win.spin; spinDir: win.spinDir; sspin: win.sspin; sdir: win.sdir
        users: win.userModel; userIdx: win.userIdx; userLabel: win.shownName; avatar: win.curAvatar
        sessionName: win.curSess.name; sessionCount: win.sessions.length
        canSwitchMenu: win.users.length > 1
        buffer: win.buffer; busy: win.busy; leaving: win.leaving; reveal: win.reveal; canReveal: true; scanning: win.scanning
        status: win.busy ? "Checking…" : (win.failure !== "" ? win.failure : (win.notice !== "" ? win.notice : (win.capsOn ? "Caps Lock is on" : "")))
        statusKind: win.busy ? "" : (win.failure !== "" ? "bad" : ((win.notice === "" && win.capsOn) ? "caps" : ""))
        hint: win.scanning ? "Touch the fingerprint reader, or type your password" : (win.fpFeature ? "Type your password, or press Enter to use your fingerprint" : win.greeting)
        fpHint: win.scanning || win.fpFeature
        wifiName: win.wifiName; batText: win.batText
        kbText: win.layouts !== "" ? win.layouts.replace(/,/g, " · ") + (win.kbToggle !== "" && win.layouts.indexOf(",") >= 0 ? "   (" + win.kbToggle + ")" : "") : ""
        sysmode: win.sysmode
        menu: win.menu; menuTitle: win.menu === "user" ? "Log in as" : "Desktop"; menuItems: win.menuList
        powerAsk: win.powerAsk
        onSubmit: win.submit()
        onTyped: t => { win.buffer = t; if (t.length > 0 && win.failure !== "" && !cooldownT.running) win.failure = ""; win.kick(false) }
        onKeyed: ev => win.handleKey(ev)
        onUserStep: d => win.cycleUser(d)
        onUserPick: i => win.pickUser(i)
        onSessionStep: d => win.cycleSession(d)
        onMenuToggle: k => { win.menu = win.menu === k ? "" : k; win.focusInput() }
        onMenuPick: i => { if (win.menu === "user") win.pickUser(i); else if (win.menu === "session") win.pickSession(i) }
        onRevealToggle: { win.reveal = !win.reveal; win.focusInput() }
        onPowerPress: w => win.powerDo(w)
    }
    LoginLayer { id: loginLayer; anchors.fill: parent; host: ls }

    // ---------------------------------------------------------------- clock
    Column {
        visible: win.classic && win.optClock
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.16 - 22 * (1 - win.appear)
        opacity: win.appear * (1 - win.exitT)
        spacing: 4
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, win.optSeconds ? "HH:mm:ss" : "HH:mm")
            color: pal.text
            font.family: pal.uiFont
            font.pixelSize: 112
            font.features: { "zero": 1 }
            font.weight: Font.Light
            font.letterSpacing: 2
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, "dddd, d MMMM")
            color: pal.muted
            font.family: pal.uiFont
            font.pixelSize: pal.tTitle + 3
            font.letterSpacing: 0
        }
    }

    // ---------------------------------------------------------------- you + password (same as the lock screen)
    Column {
        id: who
        visible: win.classic
        anchors.horizontalCenter: parent.horizontalCenter
        readonly property real late: Math.max(0, Math.min(1, (win.appear - 0.3) / 0.7))
        y: parent.height * 0.52 + 22 * (1 - late)
        opacity: late * (1 - win.exitT)
        spacing: 20

        // profile picture in a ring (falls back to an initial); Settings can hide it (the name and password then sit where they were)
        Item {
            visible: win.optAvatar
            anchors.horizontalCenter: parent.horizontalCenter
            width: 104; height: 104
            opacity: 1 - 0.75 * win.spin
            transform: [
                Rotation { origin.x: 52; origin.y: 52; axis { x: 0; y: 1; z: 0 } angle: win.spinDir * 80 * win.spin },
                Translate { x: win.spinDir * 46 * win.spin }
            ]
            Rectangle {
                id: ripple
                anchors.fill: parent; radius: width / 2
                color: "transparent"
                border.width: 1.5; border.color: Qt.alpha(pal.accent, 0.6)
                ParallelAnimation {
                    loops: Animation.Infinite
                    running: win.classic && win.visible && pal.motion > 0.3 && !win.leaving
                    NumberAnimation { target: ripple; property: "scale"; from: 1.0; to: 1.5; duration: 2800; easing.type: Easing.OutCubic }
                    NumberAnimation { target: ripple; property: "opacity"; from: 0.55; to: 0; duration: 2800; easing.type: Easing.OutQuad }
                }
            }
            Repeater {
                model: 3
                delegate: Rectangle {
                    id: keyRing
                    required property int index
                    anchors.fill: parent; radius: width / 2
                    color: "transparent"
                    border.width: 2
                    border.color: win.failure !== "" ? pal.bad : pal.accent
                    opacity: 0
                    ParallelAnimation {
                        id: keyRingAnim
                        NumberAnimation { target: keyRing; property: "scale"; from: 1.0; to: 1.45 + 0.45 * win.energy; duration: 820; easing.type: Easing.OutCubic }
                        NumberAnimation { target: keyRing; property: "opacity"; from: 0.45 + 0.45 * win.energy; to: 0; duration: 820; easing.type: Easing.OutQuad }
                    }
                    Connections {
                        target: win
                        function onKickTickChanged() { if (win.kickTick % 3 === keyRing.index) keyRingAnim.restart() }
                    }
                }
            }
            Rectangle {
                anchors.fill: parent; radius: width / 2
                color: pal.ringFill
                border.width: 2
                border.color: Qt.alpha(win.failure !== "" ? pal.bad : pal.accent, 0.55 + 0.45 * win.energy)
            }
            Item {
                id: avBox
                anchors.centerIn: parent
                width: 92; height: 92
                layer.enabled: true
                layer.effect: MultiEffect { maskEnabled: true; maskSource: avMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
                Image {
                    id: avImg
                    anchors.fill: parent
                    source: win.curAvatar !== "" ? win.fileUrl(win.curAvatar) : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize: Qt.size(184, 184)
                    visible: status === Image.Ready
                }
            }
            Item { id: avMask; width: 92; height: 92; visible: false; layer.enabled: true
                Rectangle { anchors.fill: parent; radius: width / 2; color: "black" } }
            Text {
                anchors.centerIn: parent
                visible: avImg.status !== Image.Ready
                text: (win.shownName || "?").charAt(0).toUpperCase()
                color: pal.accent
                font.family: pal.uiFont
                font.pixelSize: 40
                font.weight: Font.Medium
            }
        }

        // name; with more than one user, quiet arrows on both sides (Left / Right work too)
        Row {
            id: nameRow
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 16
            Text {
                visible: win.users.length > 1
                anchors.verticalCenter: parent.verticalCenter
                text: "‹"; color: prevMa.containsMouse ? pal.text : pal.muted
                font.family: pal.uiFont; font.pixelSize: pal.tDisplay
                transform: PressShrink { pal: win.look; area: prevMa }
                MouseArea { id: prevMa; anchors.fill: parent; anchors.margins: -12; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { win.cycleUser(-1); win.focusInput() } }
            }
            Text {
                text: win.shownName
                color: pal.text
                font.family: pal.uiFont
                font.pixelSize: pal.tDisplay
                font.weight: Font.Medium
                opacity: 1 - 0.85 * win.spin
                transform: [
                    Rotation { origin.x: width / 2; origin.y: height / 2; axis { x: 0; y: 1; z: 0 } angle: win.spinDir * 80 * win.spin },
                    Translate { x: win.spinDir * 60 * win.spin }
                ]
            }
            Text {
                visible: win.users.length > 1
                anchors.verticalCenter: parent.verticalCenter
                text: "›"; color: nextMa.containsMouse ? pal.text : pal.muted
                font.family: pal.uiFont; font.pixelSize: pal.tDisplay
                transform: PressShrink { pal: win.look; area: nextMa }
                MouseArea { id: nextMa; anchors.fill: parent; anchors.margins: -12; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { win.cycleUser(1); win.focusInput() } }
            }
        }

        // password pill (shakes on a wrong password)
        Rectangle {
            id: pill
            anchors.horizontalCenter: parent.horizontalCenter
            width: 340; height: 48; radius: height / 2
            color: pal.boxFill
            border.width: 1
            border.color: win.failure !== "" ? pal.bad : (input.activeFocus ? pal.lineFocus : pal.line)
            Behavior on border.color { ColorAnimation { duration: pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }

            SequentialAnimation {
                id: shake
                NumberAnimation { target: pill; property: "anchors.horizontalCenterOffset"; to: -14; duration: 50 }
                NumberAnimation { target: pill; property: "anchors.horizontalCenterOffset"; to: 14; duration: 90 }
                NumberAnimation { target: pill; property: "anchors.horizontalCenterOffset"; to: -8; duration: 80 }
                NumberAnimation { target: pill; property: "anchors.horizontalCenterOffset"; to: 0; duration: 60 }
            }
            Connections { target: win; function onShakeTickChanged() { if (pal.motion > 0.05) shake.restart() } }

            // the fingerprint reader is listening: a soft ring breathes round the box
            Rectangle {
                anchors.fill: parent; anchors.margins: -6; radius: height / 2
                color: "transparent"
                border.width: 1.5; border.color: pal.accent
                visible: win.scanning && !win.busy && win.failure === ""
                opacity: 0.2
                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    running: win.classic && win.scanning && !win.busy && pal.motion > 0.05
                    NumberAnimation { to: 0.75; duration: 1000; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 0.2; duration: 1000; easing.type: Easing.InOutSine }
                }
            }
            // a ring leaves the pill on every key press
            Rectangle {
                id: ring
                anchors.fill: parent; radius: parent.radius
                color: "transparent"
                border.width: 2
                border.color: win.failure !== "" ? pal.bad : pal.accent
                opacity: 0
                ParallelAnimation {
                    id: ringAnim
                    NumberAnimation { target: ring; property: "scale"; from: 1.0; to: 1.14; duration: 440; easing.type: Easing.OutCubic }
                    NumberAnimation { target: ring; property: "opacity"; from: 0.55; to: 0; duration: 440; easing.type: Easing.OutQuad }
                }
            }
            Connections { target: win; function onKickTickChanged() { ringAnim.restart() } }

            // the password as dots: each one pops in with a little overshoot; they ripple while PAM checks
            property real wave: 0
            NumberAnimation on wave { from: 0; to: 6.2832; duration: 900; loops: Animation.Infinite; running: win.classic && win.busy && pal.motion > 0.3 }
            Row {
                anchors.centerIn: parent
                spacing: 8
                visible: !win.reveal
                Repeater {
                    model: Math.min(win.buffer.length, 14)
                    delegate: Rectangle {
                        required property int index
                        width: 9; height: 9; radius: 4.5
                        color: win.failure !== "" ? pal.bad : pal.text
                        NumberAnimation on scale { from: pal.motion > 0.05 ? 0.2 : 1; to: 1; duration: 240; easing.type: Easing.OutBack; easing.overshoot: 2.4 }
                        NumberAnimation on opacity { from: 0; to: 1; duration: 150 }
                        transform: Translate { y: win.busy ? -4 * Math.sin(pill.wave - index * 0.7) : 0 }
                    }
                }
            }

            TextInput {
                id: input
                anchors.fill: parent
                anchors.leftMargin: 24; anchors.rightMargin: 24
                verticalAlignment: TextInput.AlignVCenter
                horizontalAlignment: TextInput.AlignHCenter
                echoMode: TextInput.Password
                passwordCharacter: "•"
                color: "transparent"            // the dots above are the visible password
                selectionColor: "transparent"
                selectedTextColor: "transparent"
                cursorVisible: false
                cursorDelegate: Item {}
                font.family: pal.uiFont
                font.pixelSize: pal.tTitle + 2
                enabled: !win.busy && !win.leaving
                focus: true
                maximumLength: 256
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                text: win.buffer
                onTextEdited: { win.buffer = text; if (text.length > 0 && win.failure !== "" && !cooldownT.running) win.failure = ""; win.kick(false) }
                onAccepted: win.submit()
                Connections { target: win; function onBufferChanged() { if (input.text !== win.buffer) input.text = win.buffer } }
                Keys.onPressed: event => win.handleKey(event)
                // keep the keyboard on the box (the window only gets focus once the compositor maps it)
                Timer { interval: 80; repeat: true; running: win.classic && !input.activeFocus && !win.leaving; onTriggered: input.forceActiveFocus() }
            }
            Text {
                anchors.centerIn: parent
                width: parent.width - 110
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideLeft
                visible: win.reveal && win.buffer.length > 0
                text: win.buffer
                color: win.failure !== "" ? pal.bad : pal.text
                font.family: pal.uiFont
                font.pixelSize: pal.tTitle
            }
            Text {
                visible: win.buffer.length > 0 && !win.busy
                anchors.right: parent.right; anchors.rightMargin: 20; anchors.verticalCenter: parent.verticalCenter
                text: win.reveal ? "hide" : "show"
                color: eyeMa.containsMouse ? pal.text : pal.muted
                font.family: pal.uiFont; font.pixelSize: pal.tCap
                transform: PressShrink { pal: win.look; area: eyeMa }
                MouseArea { id: eyeMa; anchors.fill: parent; anchors.margins: -9; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { win.reveal = !win.reveal; win.focusInput() } }
            }
            Text {
                anchors.centerIn: parent
                visible: win.buffer === "" && !win.busy
                text: win.awaiting && win.notice !== "" ? "Answer" : "Password"
                color: pal.textFaint
                font.family: pal.uiFont
                font.pixelSize: pal.tBody + 1
            }
        }

        Text {
            id: statusLine
            readonly property int hour: clock.date.getHours()
            readonly property string greeting: hour < 5 ? "Good night" : (hour < 12 ? "Good morning" : (hour < 18 ? "Good afternoon" : "Good evening"))
            readonly property string idleHint: win.scanning ? "Touch the fingerprint reader, or type your password"
                                             : (win.fpFeature ? "Type your password, or press Enter to use your fingerprint" : greeting)
            anchors.horizontalCenter: parent.horizontalCenter
            height: 18
            text: win.busy ? "Checking…" : (win.failure !== "" ? win.failure : (win.notice !== "" ? win.notice : (win.capsOn ? "Caps Lock is on" : idleHint)))
            color: win.failure !== "" && !win.busy ? pal.bad : ((win.capsOn && win.notice === "" && !win.busy) ? pal.accent2 : pal.muted)
            font.family: pal.uiFont
            font.pixelSize: pal.tCap + 1
        }
    }

    // ---------------------------------------------------------------- sysmode tag, bottom centre (as on the lock screen)
    Text {
        visible: win.sysmode !== "" && win.sysPos !== "off"
        anchors.horizontalCenter: (win.sysPos === "bottom" || win.sysPos === "top") ? parent.horizontalCenter : undefined
        anchors.left: win.sysPos.indexOf("left") >= 0 ? parent.left : undefined
        anchors.right: win.sysPos.indexOf("right") >= 0 ? parent.right : undefined
        anchors.leftMargin: 36; anchors.rightMargin: 36
        anchors.bottom: win.sysPos.indexOf("bottom") === 0 ? parent.bottom : undefined
        anchors.top: win.sysPos.indexOf("top") === 0 ? parent.top : undefined
        anchors.bottomMargin: 36; anchors.topMargin: 36
        opacity: win.appear * (1 - win.exitT)
        text: pal.zen ? "Sysmode · " + win.sysmode : "SYSMODE · " + win.sysmode.toUpperCase()
        color: Qt.alpha(pal.accent, 0.7)
        font.family: pal.uiFont
        font.pixelSize: 12
        font.weight: pal.zen ? Font.Medium : Font.Medium
        font.letterSpacing: pal.zen ? 0.2 : 2
    }

    // ---------------------------------------------------------------- Wi-Fi name / battery, top right (switches in Settings; system data only)
    property string wifiName: ""
    property string batText: ""
    readonly property bool wantSys: classic ? (optWifi || optBattery) : (layoutId === "custom" ? (customHas("wifi") || customHas("battery")) : (loginParts.wifi === true || loginParts.battery === true))
    Process {
        id: sysPoll
        command: ["sh", "-c", "w=$(nmcli -t -f ACTIVE,SSID dev wifi 2>/dev/null | sed -n 's/^yes://p' | head -n1); [ -n \"$w\" ] || w=$(iwgetid -r 2>/dev/null); "
                 + "b=''; for d in /sys/class/power_supply/BAT*; do [ -r \"$d/capacity\" ] && { b=\"$(cat \"$d/capacity\")%\"; case \"$(cat \"$d/status\" 2>/dev/null)\" in Charging) b=\"$b · charging\";; esac; break; }; done; "
                 + "printf '%s\\n%s\\n' \"$w\" \"$b\""]
        stdout: StdioCollector {
            onStreamFinished: { var l = text.split("\n"); win.wifiName = l[0] || ""; win.batText = l[1] || "" }
        }
    }
    Timer { interval: 30000; repeat: true; running: win.wantSys && !win.leaving; triggeredOnStart: true; onTriggered: sysPoll.running = true }
    Row {
        visible: win.classic && ((win.optWifi && win.wifiName !== "") || (win.optBattery && win.batText !== ""))
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 28
        anchors.rightMargin: 32
        spacing: 20
        opacity: win.appear * (1 - win.exitT)
        Text { visible: win.optBattery && win.batText !== ""; text: win.batText; color: pal.muted; font.family: pal.uiFont; font.pixelSize: pal.tCap + 2 }
        Text { visible: win.optWifi && win.wifiName !== ""; text: win.wifiName; color: pal.muted; font.family: pal.uiFont; font.pixelSize: pal.tCap + 2 }
    }

    // ---------------------------------------------------------------- bottom left: Switch user + the desktop (session), as chips like the lock screen's
    // "Switch user"; each opens a small list above it. Left / Right and Tab still work from the keyboard. Power stays bottom right.
    property string menu: ""              // "" | "user" | "session"
    function pickUser(i) { if (i !== userIdx) cycleUser(i - userIdx); menu = ""; win.focusInput() }
    function pickSession(i) { if (i !== sessIdx) { spinSession(i - sessIdx); sessIdx = i } menu = ""; win.focusInput() }
    component SwChip: Rectangle {
        id: chip
        property string label: ""
        property string glyph: ""
        property bool on: false
        property bool arrows: false            // a ‹ and a › on the sides: step to the previous / next one without opening the list
        property real slide: 0                 // 1 -> 0 on every change (win.spin / win.sspin): the label turns in from slideDir's side
        property int slideDir: 1
        signal clicked()
        signal prev()
        signal next()
        width: chipRow.implicitWidth + 30; height: 34; radius: 17
        color: chipMa.pressed ? Qt.alpha(pal.accent, 0.34) : chipMa.containsMouse || on ? Qt.alpha(pal.accent, 0.22) : Qt.alpha(pal.surface, 0.7)
        border.width: 1
        border.color: pal.line
        Behavior on color { ColorAnimation { duration: pal.dFast } }
        transform: PressShrink { pal: win.look; area: chipMa }
        MouseArea { id: chipMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: chip.clicked() }
        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 8
            Text {
                visible: chip.arrows
                anchors.verticalCenter: parent.verticalCenter
                text: "‹"; color: arrL.containsMouse ? pal.text : pal.muted; font.family: pal.uiFont; font.pixelSize: pal.tCap + 5
                MouseArea { id: arrL; anchors.fill: parent; anchors.margins: -7; anchors.leftMargin: -15; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: chip.prev() }
            }
            Text { visible: chip.glyph !== ""; anchors.verticalCenter: parent.verticalCenter; text: chip.glyph; color: pal.accent; font.family: pal.uiFont; font.pixelSize: pal.tCap + 2 }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.label; color: pal.text; font.family: pal.uiFont; font.pixelSize: pal.tCap + 1
                opacity: 1 - 0.85 * chip.slide
                transform: [
                    Rotation { origin.x: width / 2; origin.y: height / 2; axis { x: 0; y: 1; z: 0 } angle: chip.slideDir * 80 * chip.slide },
                    Translate { x: chip.slideDir * 18 * chip.slide }
                ]
            }
            Text { anchors.verticalCenter: parent.verticalCenter; text: chip.on ? "▾" : "▴"; color: pal.muted; font.family: pal.uiFont; font.pixelSize: pal.tCap }
            Text {
                visible: chip.arrows
                anchors.verticalCenter: parent.verticalCenter
                text: "›"; color: arrR.containsMouse ? pal.text : pal.muted; font.family: pal.uiFont; font.pixelSize: pal.tCap + 5
                MouseArea { id: arrR; anchors.fill: parent; anchors.margins: -7; anchors.rightMargin: -15; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: chip.next() }
            }
        }
    }
    component SwRow: Rectangle {
        id: sr
        property string label: ""
        property string sub: ""
        property string pic: ""
        property string initial: ""
        property bool current: false
        property bool showPic: true
        signal clicked()
        width: parent ? parent.width : 230; height: 40; radius: 6
        transform: PressShrink { pal: win.look; area: srMa }
        color: srMa.pressed ? Qt.alpha(pal.accent, 0.3) : srMa.containsMouse ? Qt.alpha(pal.accent, 0.2) : (current ? Qt.alpha(pal.accent, 0.1) : "transparent")
        Item {
            id: srPic
            visible: sr.showPic
            x: 8; anchors.verticalCenter: parent.verticalCenter
            width: sr.showPic ? 26 : 0; height: 26
            Rectangle { anchors.fill: parent; radius: width / 2; color: Qt.alpha(pal.surface, 0.9); border.width: 1; border.color: Qt.alpha(pal.accent, 0.5) }
            Image {
                id: srImg
                anchors.fill: parent; anchors.margins: 2
                source: sr.pic !== "" ? win.fileUrl(sr.pic) : ""
                sourceSize: Qt.size(48, 48); fillMode: Image.PreserveAspectCrop; asynchronous: true
                visible: false
            }
            Item { id: srMask; anchors.fill: srImg; visible: false; layer.enabled: true; Rectangle { anchors.fill: parent; radius: width / 2 } }
            MultiEffect { anchors.fill: srImg; source: srImg; visible: srImg.status === Image.Ready; maskEnabled: true; maskSource: srMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
            Text { anchors.centerIn: parent; visible: srImg.status !== Image.Ready; text: sr.initial; color: pal.accent; font.family: pal.uiFont; font.pixelSize: pal.tCap + 1; font.weight: Font.Medium }
        }
        Column {
            anchors { left: srPic.right; leftMargin: sr.showPic ? 10 : 12; right: srDot.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
            Text { width: parent.width; elide: Text.ElideRight; text: sr.label; color: pal.text; font.family: pal.uiFont; font.pixelSize: pal.tBody; font.weight: sr.current ? Font.Medium : Font.Normal }
            Text { width: parent.width; elide: Text.ElideRight; visible: sr.sub !== ""; text: sr.sub; color: pal.muted; font.family: pal.uiFont; font.pixelSize: pal.tCap }
        }
        Rectangle { id: srDot; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } width: 6; height: 6; radius: 3; color: pal.accent; visible: sr.current }
        MouseArea { id: srMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sr.clicked() }
    }
    Item {
        anchors.left: parent.left; anchors.bottom: parent.bottom
        anchors.leftMargin: 32; anchors.bottomMargin: 32
        width: swCol.width; height: swCol.height
        opacity: win.appear * (1 - win.exitT)
        visible: win.classic && opacity > 0.01
        Column {
            id: swCol
            spacing: 8
            // the open list (users or sessions), above the chips
            Rectangle {
                id: listBox
                visible: win.menu !== ""
                opacity: listGrow.t
                transform: GrowFrom { id: listGrow; pal: win.look; shown: win.menu !== ""; ox: win.menu === "session" ? Math.min(listBox.width, userChip.width + 30) : 30; oy: listBox.height }
                width: 250
                height: Math.min(listCol.height + 16, win.height * 0.45)     // many desktops installed: the list scrolls
                radius: 14
                color: Qt.alpha(pal.surface, 0.92)
                border.width: 1
                border.color: pal.line
                Flickable {
                    anchors.fill: parent
                    contentWidth: width
                    contentHeight: listCol.height + 16
                    clip: true
                    interactive: contentHeight > height
                    boundsBehavior: Flickable.StopAtBounds
                    RubberBand { pal: win.look }
                Column {
                    id: listCol
                    x: 8; y: 8
                    width: parent.width - 16
                    spacing: 2
                    Text {
                        x: 6; height: 22
                        verticalAlignment: Text.AlignVCenter
                        text: win.menu === "user" ? "Log in as" : "Desktop"
                        color: pal.muted; font.family: pal.uiFont; font.pixelSize: pal.tCap
                    }
                    Repeater {
                        model: win.menu === "user" ? win.users : []
                        delegate: SwRow {
                            required property var modelData
                            required property int index
                            label: win.nameOf(modelData)
                            sub: modelData.full !== "" && modelData.full !== label ? modelData.name : (label !== modelData.name ? modelData.name : "")
                            pic: win.avatarOf(modelData.name)
                            initial: (label || "?").charAt(0).toUpperCase()
                            current: index === win.userIdx
                            onClicked: win.pickUser(index)
                        }
                    }
                    Repeater {
                        model: win.menu === "session" ? win.sessions : []
                        delegate: SwRow {
                            required property var modelData
                            required property int index
                            showPic: false
                            label: modelData.name
                            current: index === win.sessIdx
                            onClicked: win.pickSession(index)
                        }
                    }
                }
                }
            }
            Row {
                spacing: 10
                SwChip {
                    id: userChip
                    glyph: "◎"
                    label: win.users.length > 1 ? "Switch user" : win.curUser.name
                    on: win.menu === "user"
                    arrows: win.users.length > 1
                    onPrev: { win.cycleUser(-1); win.focusInput() }
                    onNext: { win.cycleUser(1); win.focusInput() }
                    onClicked: { win.menu = win.menu === "user" ? "" : "user"; win.focusInput() }
                }
                SwChip {
                    visible: win.optSession
                    glyph: "▣"
                    label: win.curSess.name
                    on: win.menu === "session"
                    arrows: win.sessions.length > 1
                    slide: win.sspin; slideDir: win.sdir
                    onPrev: { win.cycleSession(-1); win.focusInput() }
                    onNext: { win.cycleSession(1); win.focusInput() }
                    onClicked: { win.menu = win.menu === "session" ? "" : "session"; win.focusInput() }
                }
                Text {
                    visible: win.layouts !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    leftPadding: 6
                    text: "⌨  " + win.layouts.replace(/,/g, " · ") + (win.kbToggle !== "" && win.layouts.indexOf(",") >= 0 ? "   (" + win.kbToggle + " switches)" : "")
                    color: pal.muted; font.family: pal.uiFont; font.pixelSize: pal.tCap + 1
                }
            }
        }
    }
    Timer { id: powerT; interval: 4000; onTriggered: win.powerAsk = "" }      // an unanswered "Click again" is forgotten
    // the three power actions: the commands are fixed HERE, a layout (or theme.json) only ever sends one of these three names
    readonly property var powerItems: [{ t: "Sleep", c: ["systemctl", "suspend"], ask: false }, { t: "Restart", c: ["systemctl", "reboot"], ask: true }, { t: "Shut down", c: ["systemctl", "poweroff"], ask: true }]
    function powerDo(t) {
        var it = null
        for (var i = 0; i < powerItems.length; i++) if (powerItems[i].t === t) it = powerItems[i]
        if (!it) return
        if (it.ask && win.powerAsk !== it.t) { win.powerAsk = it.t; powerT.restart(); return }
        win.powerAsk = ""
        if (win.preview) win.failure = it.t + " (not in preview)"; else Quickshell.execDetached(it.c)
    }
    Row {
        visible: win.classic && win.optPower
        anchors.right: parent.right; anchors.bottom: parent.bottom
        anchors.rightMargin: 32; anchors.bottomMargin: 24
        opacity: win.appear * (1 - win.exitT)
        spacing: 24
        Repeater {
            model: [{ t: "Sleep", c: ["systemctl", "suspend"], ask: false }, { t: "Restart", c: ["systemctl", "reboot"], ask: true }, { t: "Shut down", c: ["systemctl", "poweroff"], ask: true }]
            delegate: Text {
                required property var modelData
                text: win.powerAsk === modelData.t ? modelData.t + "? Click again" : modelData.t
                color: win.powerAsk === modelData.t ? pal.bad : (hov.containsMouse ? pal.text : pal.muted)
                font.family: pal.uiFont
                font.pixelSize: pal.tCap + 2
                Behavior on color { ColorAnimation { duration: pal.dFast } }
                transform: PressShrink { pal: win.look; area: hov }
                HoldArea {
                    id: hov
                    anchors.fill: parent; anchors.margins: -9
                    hold: modelData.ask
                    barColor: pal.bad
                    onTapped: win.powerDo(modelData.t)
                    onConfirmed: { win.powerAsk = modelData.t; win.powerDo(modelData.t) }
                }
            }
        }
    }

    // success: the screen settles into the theme colour as the session starts
    Rectangle { anchors.fill: parent; color: pal.bg; opacity: win.exitT * win.exitT; z: 50 }
}
