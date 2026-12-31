import QtQuick
import "Greys.js" as Greys

// The ONE interface between a screen that logs someone in (Lock.qml, greeter/shell.qml, the Login builder's preview) and the layouts
// (LoginHearth / LoginLedger / LoginCustom). The host fills these properties in and answers the signals; a layout
// reads only `host.*` and never knows who it runs in. So the same layout file is the lock screen, the login manager and the preview.
// Everything here is DATA to show: no user, session or command is ever named by a layout, a host maps the short words below itself.
QtObject {
    id: s
    property var pal
    // the password box's fill: the host's own (the login manager gives one) or, from the plain desktop palette, its surface colour. Without this the box had NO colour
    // on the lock screen (the desktop palette has no boxFill) and showed up plain white, with the white dots typed into it invisible.
    readonly property color boxFill: pal && pal.boxFill !== undefined ? pal.boxFill
        : (pal && pal.surface !== undefined ? Qt.alpha(pal.surface, 0.85) : Qt.alpha(Greys.black, 0.2))
    property string layout: "classic"
    property var parts: ({})                 // { clock, date, avatar, session, power, wifi, battery, keyboard, fingerprint } booleans
    property var items: []                   // "Your own" layout only: the cleaned list of pieces (LoginLayouts.js cleanItems), each { id, kind, x, y, scale, ... }
    property bool editing: false             // the builder's preview: the pieces can be picked and dragged (nothing takes the keyboard)
    property string pick: ""                 // the id of the piece the builder has picked
    property real viewScale: 1               // editing only: how much the builder shrinks the screen (outlines and grips are drawn bigger by 1 / this, so they stay readable)
    property real clockScale: 1.0            // 0.6 .. 1.5
    property real dim: 0                     // 0 .. 0.9: the theme colour laid over the background under the layout
    property string pulseStyle: "soft"       // what leaves the password box when you type: soft | beat | glow | ring | off (TypePulse.qml)
    property real pulseStrength: 1
    property real pulseReach: 1
    property real pulseSpeed: 1
    property string pulseColor: "accent"     // accent | text (the theme's white or black)
    property bool pulseDemo: false           // the builder's preview: a pulse can be fired by hand
    property bool interactive: true          // false in the builder's preview: nothing takes the keyboard
    // time
    property var now: new Date()
    property bool seconds: false
    property bool clock24: true
    // motion (the host's own numbers)
    property real appear: 1
    property real exitT: 0
    property real energy: 0
    property int kickTick: 0
    property int shakeTick: 0
    property real spin: 0
    property int spinDir: 1
    property real sspin: 0
    property int sdir: 1
    // who logs in
    property var users: []                   // [{ name, label, sub, avatar }]   avatar = a file path or ""
    property int userIdx: 0
    property string userLabel: ""
    property string avatar: ""
    property string sessionName: ""
    property int sessionCount: 0
    property bool canSwitchMenu: false       // a list of users to pick from can open (greeter: more than one user; lock: Switch user allowed)
    // the password
    property string buffer: ""
    property bool busy: false
    property bool leaving: false
    property bool reveal: false
    property bool canReveal: false
    property bool scanning: false
    property string status: ""               // Checking... / the failure / a PAM message / Caps Lock is on
    property string statusKind: ""           // "" | bad | caps
    property string hint: ""                 // what is shown while nothing else is to say
    property bool fpHint: false              // the hint is about the fingerprint reader (the Fingerprint hint part hides it)
    // small facts
    property string wifiName: ""
    property string batText: ""
    property bool batLow: false
    property string kbText: ""
    property string sysmode: ""
    // the Glance layout (LoginGlance.qml): its options (LoginLayouts.js glance()) and the facts only it draws. All default to "nothing", so a host that never fills them in (the login manager) is unchanged.
    property var glance: ({ style: "centre", chips: "chips", power: "bar", clock: "stacked", media: true, notes: true, rest: 25, message: "" })
    property bool batCharging: false
    property string btText: ""               // "" = unknown / off: no chip
    property int notifCount: 0               // a COUNT only, never the text of a notification
    property bool hasMedia: false
    property string mediaTitle: ""
    property string mediaArtist: ""
    property string mediaArt: ""             // a file path or "" (the shell hands over a local file only)
    property bool mediaPlaying: false
    property real mediaProgress: 0           // 0 .. 1
    signal mediaAct(string what)             // "prev" | "toggle" | "next": the host maps it to its own player
    // lists (the host's "Switch user" / desktop lists)
    property string menu: ""                 // "" | user | session
    property string menuTitle: ""
    property var menuItems: []               // [{ label, sub, pic, initial, current, showPic }]
    property string powerAsk: ""             // "Restart" / "Shut down" asked once, waiting for the second click

    signal submit()
    signal typed(string text)
    signal keyed(var event)
    signal userStep(int d)
    signal userPick(int i)
    signal sessionStep(int d)
    signal menuToggle(string kind)
    signal menuPick(int i)
    signal revealToggle()
    signal powerHeld(string what)            // Restart / Shut down held with the mouse: no second ask
    signal powerPress(string what)           // "Sleep" | "Restart" | "Shut down": the host maps it to its own fixed command
    signal itemPick(string id)               // editing only: a piece was pressed ("" = the empty screen)
    signal itemMove(string id, real fx, real fy)   // editing only: a piece was dropped at its centre (fx, fy) as a share of the screen
    signal itemResize(string id, string prop, real value)   // editing only: a piece was resized ("scale", or "w" for the password box and the line)

    function on(k) { return !parts || parts[k] !== false }
    readonly property bool pClock: on("clock")
    readonly property bool pDate: on("date")
    readonly property bool pAvatar: on("avatar")
    readonly property bool pSession: on("session") && sessionName !== ""
    readonly property bool pPower: on("power")
    readonly property bool pWifi: on("wifi") && wifiName !== ""
    readonly property bool pBattery: on("battery") && batText !== ""
    readonly property bool pKeyboard: on("keyboard") && kbText !== ""
    readonly property bool pFingerprint: on("fingerprint")

    readonly property string timeText: clock24 ? Qt.formatDateTime(now, seconds ? "HH:mm:ss" : "HH:mm")
                                               : Qt.formatDateTime(now, seconds ? "h:mm:ss AP" : "h:mm AP").replace(/\s*[AP]M$/i, "")
    readonly property string ampm: clock24 ? "" : Qt.formatDateTime(now, "AP")
    readonly property string dateText: Qt.formatDateTime(now, "dddd, d MMMM")
    // the line under the password: what is going on, else the hint (the fingerprint wording can be switched off)
    readonly property string line: status !== "" ? status : ((fpHint && !pFingerprint) ? "" : hint)
    readonly property color lineColor: !pal ? "white" : (statusKind === "bad" ? pal.bad : (statusKind === "caps" ? (pal.warn !== undefined ? pal.warn : pal.accent2) : pal.muted))
}
