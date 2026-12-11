import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "LoginLayouts.js" as LL
import "WidgetData.js" as WD

// The Lock & login builder: ONE window with two tabs, Lock screen | Login screen (the header). The preview is the real layout code
// (LoginLayer.qml + LoginState.qml, the same files the lock screen and the login manager run) with the people "nex", "sam" and "guest" and your
// real wallpaper; the sections are a vertical rail on the RIGHT (Layout / Parts / Look) that open a panel beside the window, the window and the
// panel centred on the screen as one pair. Three equal gaps: edge | preview | menu | edge.
//   The layout "Your own" is a free editor: every piece (clock, picture, password box, power words ...) is placed by dragging it in the preview,
//   resized with its grip, restyled or deleted in the Pieces panel (arrow keys nudge, Delete removes, Ctrl+Z undoes). The password box always stays.
//   "Same for the lock screen and the login screen" (on by default): one layout + parts + look for both. Off: each has its own (an
//   "Editing" switch picks which one the window shows).
// Placing is the same for everything: drag a chip from the tray under the picture onto it (a click adds one in the middle), drag a thing to move it
// (it snaps; Alt = free), the round grip resizes, the nine-spot grid in the panel jumps it to a place. On the lock screen tab the Widgets section does this
// for the lock screen's widgets too (LockPreview.qml laid over the picture, right-click for the menu).
// The lock screen applies at once. The login manager only reads theme.json, so it changes at the next login: "Sync now" runs
// scripts/halcyon-greeter.sh sync (what the Settings > Login screen choices do too).
Item {
    id: root
    property var pal
    property bool open: false
    property var opt: ({})
    property string sysmode: ""
    property var starData: null
    property bool profileStars: true
    property bool clock24: true
    property string wallpaperPath: ""
    property var env: null                // the shell: the lock screen's widgets are drawn with its feeds
    signal changed(string key, var value)
    signal closed()
    signal tabPicked(string k)            // the builder strip (Bar / Desktop / Widgets / Notifications / Lock & login)
    signal tabChosen(string t)            // the window's own two tabs changed: lock | login (Settings.qml remembers it)
    signal openWidget(string uid)         // the Widget builder on one lock screen widget
    signal openWidgets()                  // the Widget builder on the lock screen's widgets
    signal syncRequested()
    property string sec: "layout"
    property string wantTab: "login"      // the tab Settings.qml asks for (lock | login)
    property string edit: "login"         // the tab being shown: the screen the preview draws
    function pickTab(t) { if (t !== "lock") t = "login"; edit = t; tabChosen(t) }
    onWantTabChanged: edit = wantTab === "lock" ? "lock" : "login"
    onEditChanged: { if (sec === "widgets" && edit !== "lock") sec = isCustom ? "pieces" : "layout"; lockPv.sel = []; lockPv.menuOpen = false }

    // ---------------------------------------------------------------- what is being edited
    readonly property bool same: opt.loginSame !== false
    readonly property string who: same ? "login" : edit          // whose settings are changed (one shared set while "Same" is on)
    readonly property bool lockSide: edit === "lock"             // the screen the preview shows
    readonly property bool widgetsMode: lockSide && sec === "widgets"      // the lock screen's widgets are being placed (the layout is only drawn, dimmed)
    readonly property bool trayOn: widgetsMode || (isCustom && sec === "pieces")
    function flag(k, d) { return opt && opt[k] !== undefined ? opt[k] === true : d }
    function num(k, d) { return opt && opt[k] !== undefined ? Number(opt[k]) : d }
    readonly property bool lockWidgetsOn: WD.isOn(opt, "lock")
    readonly property bool starsMaster: !opt || opt.stars !== false
    readonly property bool splashMaster: !opt || opt.splash !== false
    // Sliders send a value for every pixel of a drag, and every value rewrites the shared options (and re-blurs the real wallpaper):
    // putLive passes the first at once, then at most one every 70 ms, always ending on the last value.
    property var pendingLive: ({})
    function putLive(k, v) {
        if (liveT.running) { var q = pendingLive; q[k] = v; pendingLive = q; return }
        put(k, v); liveT.start()
    }
    Timer {
        id: liveT
        interval: 70
        onTriggered: { var q = root.pendingLive; root.pendingLive = ({}); var any = false; for (var k in q) { root.put(k, q[k]); any = true } if (any) liveT.start() }
    }
    function flushLive() { var q = root.pendingLive; root.pendingLive = ({}); for (var k in q) root.put(k, q[k]) }
    readonly property var lockResetValues: ({ lockBg: "solid", lockBlur: 40, lockTint: 0.55, lockWidgets: false, lockSwitch: false,
                                              lockDeskWidgetsOn: true, starsLock: true, splashLock: true, splashUnlock: true })
    readonly property string layoutId: LL.layout(opt, who)
    readonly property var parts: LL.parts(opt, who)
    readonly property var lookv: LL.look(opt, who)
    readonly property real dimV: LL.dimOf(opt, who)
    readonly property bool newLayout: layoutId !== "classic"
    readonly property bool isCustom: layoutId === "custom"
    function put(k, v) { root.changed(k, v) }
    function setLayout(id) {
        put(LL.srcOf(opt, who) + "Layout", id)
        // the first time "Your own" is picked it starts as a real list (the centred starter), so every later edit is a change of something you can see
        if (id === "custom") {
            if (!Array.isArray(opt[LL.srcOf(opt, who) + "Items"])) itemsPut(LL.starter("centre"))
            root.sec = "pieces"
        } else if (root.sec === "pieces") root.sec = "parts"
    }

    // ---------------------------------------------------------------- "Your own": the pieces
    readonly property var itemsNow: LL.items(opt, who)                    // always a clean list (the starter before anything was placed)
    property string pickId: ""
    property bool typing: false                                           // a text box in the panel has the keyboard: the window's keys stay out of its way
    property var undoStack: []
    function pieceOf(id) { for (var i = 0; i < itemsNow.length; i++) if (itemsNow[i].id === id) return itemsNow[i]; return null }
    readonly property var pickItem: pieceOf(pickId)
    readonly property var shownItems: lockSide ? itemsNow.filter(function (i) { return !LL.loginOnly[i.kind] }) : itemsNow     // the lock screen has no session / keyboard layout
    onItemsNowChanged: { if (pickId !== "" && !pieceOf(pickId)) pickId = "" }
    function itemsPut(list) { var r = LL.setItems(opt, who, list); put(r[0], r[1]) }
    function commit(list) { var u = undoStack.slice(-11); u.push(itemsNow); undoStack = u; itemsPut(list) }
    function undo() { if (undoStack.length === 0) return; var u = undoStack.slice(), l = u.pop(); undoStack = u; itemsPut(l) }
    function addPiece(kind) { var l = LL.addItem(itemsNow, kind); if (l.length === itemsNow.length) return; commit(l); pickId = l[l.length - 1].id }
    // a piece dropped from the tray lands where it was let go (fx, fy = 0 .. 1 of the screen)
    function addPieceAt(kind, fx, fy) {
        var l = LL.addItem(itemsNow, kind); if (l.length === itemsNow.length) return
        var nid = l[l.length - 1].id
        if (fx >= 0) l = LL.patchItem(l, nid, { x: Math.max(0.04, Math.min(0.96, fx)), y: Math.max(0.04, Math.min(0.96, fy)) })
        commit(l); pickId = nid
    }
    function removePiece(id) { commit(LL.removeItem(itemsNow, id)); if (pickId === id) pickId = "" }
    function patchPiece(id, patch) { commit(LL.patchItem(itemsNow, id, patch)) }
    function startFrom(id) { commit(LL.starter(id)); pickId = "" }
    function nudge(dx, dy) { var it = pickItem; if (it) patchPiece(it.id, { x: it.x + dx, y: it.y + dy }) }
    function pieceTitle(it) { return it.kind === "label" ? ("Text: " + (it.text || "(empty)")) : LL.kindNames[it.kind] }
    onIsCustomChanged: { if (root.sec === "parts" || root.sec === "pieces") root.sec = isCustom ? "pieces" : "parts"; pickId = ""; undoStack = [] }

    function togglePart(k) { var r = LL.setPart(opt, who, k, !parts[k]); put(r[0], r[1]) }
    function setLook(k, v) { var r = LL.setLook(opt, who, k, v); put(r[0], r[1]) }
    function setSame(on) {
        if (!on && (opt.lockLayout === undefined || opt.lockLayout === "classic") && opt.lockParts === undefined && opt.lockLook === undefined) {
            put("lockLayout", LL.layout(opt, "login")); put("lockParts", opt.loginParts || ({})); put("lockLook", opt.loginLook || ({}))
            put("lockItems", Array.isArray(opt.loginItems) ? opt.loginItems : null)
        }
        put("loginSame", on)
    }
    function resetAll() {
        put("loginLayout", "classic"); put("loginParts", ({})); put("loginLook", ({})); put("loginItems", null)
        put("lockLayout", "classic"); put("lockParts", ({})); put("lockLook", ({})); put("lockItems", null)
        put("loginSame", true)
        liveT.stop(); pendingLive = ({})
        for (var k in lockResetValues) put(k, lockResetValues[k])
    }
    // the background the screen being edited has (the login manager copies the lock screen unless greeterBg says otherwise)
    readonly property string lockBgV: opt.lockBg === "wallpaper" || opt.lockBg === "sky" ? opt.lockBg : "solid"
    readonly property bool ownBg: !lockSide && opt.greeterBg !== undefined && opt.greeterBg !== "lock"
    readonly property string bgV: ownBg ? (opt.greeterBg === "wallpaper" || opt.greeterBg === "sky" ? opt.greeterBg : "solid") : lockBgV
    readonly property real blurV: (ownBg && opt.greeterBlur !== undefined) ? opt.greeterBlur : (opt.lockBlur !== undefined ? opt.lockBlur : 40)
    readonly property real tintV: opt.lockTint !== undefined ? opt.lockTint : 0.55
    readonly property bool starsOn: opt.starsLock !== false
    function setBg(v) {
        if (lockSide || same) { put("lockBg", v); if (!lockSide) put("greeterBg", "lock") }
        else put("greeterBg", v)
    }
    function setBlur(v) { if (!lockSide && !same) put("greeterBlur", v); else put("lockBlur", v) }

    // ---------------------------------------------------------------- the preview's people
    property int pIdx: 0
    property var now: new Date()
    Timer { interval: 30000; running: root.open; repeat: true; onTriggered: root.now = new Date() }
    readonly property var people: lockSide ? [{ name: "nex", label: "nex", sub: "", avatar: "" }]
                                           : [{ name: "nex", label: "nex", sub: "", avatar: "" }, { name: "sam", label: "sam", sub: "", avatar: "" }, { name: "guest", label: "guest", sub: "", avatar: "" }]
    readonly property var sessionsDemo: ["Hyprland", "Halcyon", "Plasma"]
    property int sIdx: 0
    onLockSideChanged: { pIdx = 0; ls.menu = ""; pickId = "" }
    LoginState {
        id: ls
        pal: root.pal
        layout: root.layoutId
        parts: root.parts
        items: root.isCustom ? root.shownItems : []
        editing: root.isCustom && !root.widgetsMode
        pick: root.pickId
        viewScale: scr.sc
        clockScale: root.lookv.clockScale
        dim: root.dimV
        interactive: false
        now: root.now
        clock24: root.clock24
        users: root.people
        userIdx: Math.min(root.pIdx, root.people.length - 1)
        userLabel: root.people[Math.min(root.pIdx, root.people.length - 1)].label
        sessionName: root.lockSide ? "" : root.sessionsDemo[root.sIdx]
        sessionCount: root.lockSide ? 0 : 3
        canSwitchMenu: root.people.length > 1
        hint: root.isCustom ? "Type your password" : (root.lockSide ? "" : "Good evening")
        wifiName: "Home-5G"; batText: "87%"
        kbText: root.lockSide ? "" : "us · de"
        menuTitle: menu === "user" ? "Log in as" : "Desktop"
        menuItems: {
            var o = []
            if (menu === "user") for (var i = 0; i < root.people.length; i++) o.push({ label: root.people[i].label, sub: "", showPic: true, initial: root.people[i].label.charAt(0).toUpperCase(), current: i === root.pIdx })
            else if (menu === "session") for (var k = 0; k < root.sessionsDemo.length; k++) o.push({ label: root.sessionsDemo[k], sub: "", showPic: false, current: k === root.sIdx })
            return o
        }
        onItemPick: id => root.pickId = id
        onItemMove: (id, fx, fy) => root.patchPiece(id, { x: fx, y: fy })
        onItemResize: (id, prop, v) => { var o = {}; o[prop] = v; root.patchPiece(id, o) }
        onUserPick: i => { root.pIdx = i; menu = "" }
        onSessionStep: d => root.sIdx = (root.sIdx + d + 3) % 3
        onMenuToggle: k => menu = (menu === k ? "" : k)
        onMenuPick: i => { if (menu === "user") root.pIdx = i; else root.sIdx = i; menu = "" }
    }

    // ---------------------------------------------------------------- the window
    opacity: open ? 1 : 0
    visible: opacity > 0.01
    focus: open
    Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
    onOpenChanged: { if (open) { edit = wantTab === "lock" ? "lock" : "login"; sec = isCustom ? "pieces" : "layout"; now = new Date(); pIdx = 0; ls.menu = ""; Qt.callLater(function () { root.forceActiveFocus() }) } else flushLive() }
    Component.onCompleted: { edit = wantTab === "lock" ? "lock" : "login"; if (open) Qt.callLater(function () { root.forceActiveFocus() }) }
    Keys.onPressed: function (e) {
        if (root.typing) return
        if (root.widgetsMode && lockPv.key(e)) { e.accepted = true; return }
        if (e.key === Qt.Key_Escape) { if (root.pickId !== "") root.pickId = ""; else root.closed(); e.accepted = true }
        else if (root.isCustom && (e.modifiers & Qt.ControlModifier) && e.key === Qt.Key_Z) { root.undo(); e.accepted = true }
        else if (root.isCustom && root.pickId !== "") {
            var st = (e.modifiers & Qt.ShiftModifier) ? 0.01 : 0.002
            if (e.key === Qt.Key_Delete || e.key === Qt.Key_Backspace) { root.removePiece(root.pickId); e.accepted = true }
            else if (e.key === Qt.Key_Left) { root.nudge(-st, 0); e.accepted = true }
            else if (e.key === Qt.Key_Right) { root.nudge(st, 0); e.accepted = true }
            else if (e.key === Qt.Key_Up) { root.nudge(0, -st); e.accepted = true }
            else if (e.key === Qt.Key_Down) { root.nudge(0, st); e.accepted = true }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(root.pal.bg, root.pal.bwScrim)
        MouseArea { anchors.fill: parent; onClicked: root.closed() }
    }

    readonly property real sideGap: 12
    readonly property real sideEdge: 12
    readonly property real cardX0: Math.max(0, (width - card.width) / 2)
    // with a panel open the window and the panel are centred on the screen as one pair
    readonly property real pairX0: Math.max(sideEdge, (width - (card.width + sideGap + panel.panelW)) / 2)
    readonly property real cardShift: Math.max(0, cardX0 - pairX0)

    Glass {
        id: card
        pal: root.pal
        x: Math.round(root.cardX0 - root.cardShift * panel.prog)
        y: Math.round((parent.height - height) / 2)
        width: Math.min(parent.width - root.pal.bwSideGap * 2 - panel.panelW - root.sideGap, Math.max(root.pal.bwMaxW, 1500))      // the preview gets all the room the panel leaves
        height: Math.min(parent.height - root.pal.bwVertGap, Math.max(root.pal.bwMaxH, 980))
        radius: root.pal.rXl
        opacityBody: root.pal.solid ? 1 : root.pal.bwBody
        border.color: root.pal.calm ? root.pal.line : Qt.alpha(root.pal.accent, 0.35)
        scale: root.open ? 1 : 0.96
        Behavior on scale { NumberAnimation { duration: root.pal.dSlow; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
        MouseArea { anchors.fill: parent; onPressed: m => { root.forceActiveFocus(); m.accepted = true } }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: root.pal.bwPad
            spacing: root.pal.bwGap

            WinHeader {
                pal: root.pal
                glyph: 0xF033E
                title: "Lock & login builder"
                sub: LL.names[root.layoutId] + "  ·  " + (root.same ? "lock screen + login screen" : (root.lockSide ? "lock screen" : "login screen"))
                leading: [
                    SegSwitch {
                        pal: root.pal
                        options: [{ k: "lock", t: "Lock screen" }, { k: "login", t: "Login screen" }]
                        current: root.edit
                        onPicked: k => root.pickTab(k)
                    },
                    CalmIconBtn { pal: root.pal; glyph: 0xF0450; tip: "Reset both screens to the classic look"; onClicked: root.resetAll() }
                ]
                onClosed: root.closed()
            }

            BuilderTabs { pal: root.pal; current: "login"; onPicked: k => root.tabPicked(k) }

            Item {
                id: stage
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                // three equal gaps: stage edge | preview | menu | stage edge
                readonly property real railW: 0
                readonly property real availW: width - 2 * 24
                readonly property real topRoom: 60                 // the section rail
                readonly property real botRoom: 84                 // the tray (30) and the line under it (28)
                readonly property real availH: height - topRoom - botRoom

                Rectangle {
                    anchors.fill: parent
                    radius: root.pal.rLg
                    color: Qt.alpha(root.pal.bg, 0.55)
                    border.width: root.pal.calm ? 0 : 1
                    border.color: root.pal.lineTint
                }

                // the screen at its real shape; the real layout runs at the real size inside and is scaled down
                Item {
                    id: scr
                    objectName: "scr"
                    readonly property real ratio: Math.max(0.5, root.width) / Math.max(0.5, root.height)
                    width: Math.max(60, Math.min(stage.availW, stage.availH * ratio))
                    height: width / ratio
                    x: Math.round((stage.width - width) / 2)
                    y: Math.round(stage.topRoom + (stage.height - stage.topRoom - stage.botRoom - height) / 2)
                    readonly property real sc: width / Math.max(1, root.width)
                    clip: true

                    Item {
                        id: world
                        width: root.width; height: root.height
                        transformOrigin: Item.TopLeft
                        scale: scr.sc
                        Rectangle { anchors.fill: parent; color: root.pal.bg }
                        // the wallpaper, blurred, under a sheet of the theme colour (what the lock screen does)
                        Item {
                            anchors.fill: parent
                            visible: root.bgV === "wallpaper" && root.wallpaperPath !== "" && wall.status === Image.Ready
                            Image {
                                id: wall
                                anchors.fill: parent
                                visible: false
                                asynchronous: true
                                cache: false
                                fillMode: Image.PreserveAspectCrop
                                source: (root.open && root.bgV === "wallpaper" && root.wallpaperPath !== "") ? "file://" + encodeURI(root.wallpaperPath).replace(/#/g, "%23").replace(/\?/g, "%3F") : ""
                                sourceSize: Qt.size(960, Math.round(960 / scr.ratio))
                            }
                            MultiEffect { anchors.fill: parent; source: wall; autoPaddingEnabled: false; blurEnabled: true; blurMax: Math.max(4, Math.min(64, Math.round(root.blurV))); blur: 1.0 }
                            Rectangle { anchors.fill: parent; color: root.pal.bg; opacity: root.tintV }
                        }
                        Loader { anchors.fill: parent; active: root.open && root.bgV === "sky"; sourceComponent: LiveSky { pal: root.pal; showMark: false } }
                        Backdrop {
                            anchors.fill: parent
                            visible: root.starsOn
                            pal: root.pal
                            mode: root.sysmode
                            avatarStars: root.starData
                            profileStars: root.profileStars
                            dots: 34
                            artStrength: 0.62
                            artFit: 0.78
                            opacity: 0.8
                        }
                        // the lock screen's widgets sit under the layout, as on the real lock screen (Lock.qml)
                        DeskWidgets {
                            anchors.fill: parent
                            visible: root.lockSide && root.lockWidgetsOn && !root.widgetsMode
                            pal: root.pal
                            env: root.env
                            opt: root.opt
                            target: "lock"
                            inert: true
                            editing: false
                            viewScale: scr.sc
                            lockLum: root.env && root.env.lockBackLum !== undefined ? root.env.lockBackLum : -1
                        }
                        LoginLayer { anchors.fill: parent; host: ls; opacity: root.widgetsMode ? 0.4 : 1; Behavior on opacity { NumberAnimation { duration: 160 } } }
                        LoginClassicMock { anchors.fill: parent; visible: !root.newLayout; opacity: root.widgetsMode ? 0.4 : 1; host: ls }
                    }
                    // placing the lock screen's widgets: the same editor the lock screen builder had, laid over the picture
                    LockPreview {
                        id: lockPv
                        anchors.fill: parent
                        visible: root.widgetsMode
                        bare: true
                        active: root.widgetsMode
                        pal: root.pal
                        env: root.env
                        opt: root.opt
                        screenW: root.width
                        screenH: root.height
                        onChanged: (k, v) => root.put(k, v)
                        onOpenWidget: uid => root.openWidget(uid)
                        onFocusWanted: root.forceActiveFocus()
                    }
                    Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: root.pal.lineTint }
                }

                // the things to drag onto the picture (a click adds one in the middle)
                BuilderTray {
                    id: tray
                    objectName: "tray"
                    visible: root.trayOn
                    pal: root.pal
                    target: scr
                    overlay: root
                    x: scr.x; width: scr.width
                    y: scr.y + scr.height + 8
                    model: root.widgetsMode ? WD.catalog.map(function (c) { return { id: c.id, name: c.name } })
                         : LL.kinds.filter(function (k) { return LL.canAdd(root.itemsNow, k, root.lockSide) }).map(function (k) { return { id: k, name: LL.kindNames[k] } })
                    onAddAt: (id, x, y, dropped) => {
                        if (root.widgetsMode) { if (dropped) lockPv.dropAt(id, x, y); else lockPv.add(id, 0.5, 0.82) }
                        else if (dropped) root.addPieceAt(id, x / Math.max(1, scr.width), y / Math.max(1, scr.height))
                        else root.addPiece(id)
                    }
                }

                // what happens to a change
                Row {
                    x: scr.x; y: stage.height - height - 6
                    spacing: 12
                    height: 28
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.lockSide ? "Lock screen: applies at once" : (root.same ? "Lock screen: at once  ·  login screen: applies at the next login" : "Applies at the next login")
                        color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap + 1
                    }
                    ActionChip { visible: !root.lockSide; pal: root.pal; implicitHeight: 28; label: "Sync now"; doneLabel: "Synced"; onClicked: root.syncRequested() }
                    Text {
                        visible: root.trayOn
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.widgetsMode ? "Drag from the tray  ·  right-click for more  ·  Del removes" : "Drag from the tray  ·  Del removes"
                        color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap + 1
                    }
                }

                SecRail {
                    pal: root.pal
                    x: Math.round((stage.width - width) / 2)
                    y: 8
                    items: {
                        var r = [{ k: "layout", t: "Layout", g: 0xF0570 }, root.isCustom ? { k: "pieces", t: "Pieces", g: 0xF0331 } : { k: "parts", t: "Parts", g: 0xF0331 }]
                        if (root.lockSide) r.push({ k: "widgets", t: "Widgets", g: 0xF072C })
                        r.push({ k: "look", t: "Look", g: 0xF06B0 })
                        return r
                    }
                    current: root.sec
                    onPicked: k => root.sec = k
                }
            }
        }
    }

    BuilderPanel {
        id: panel
        pal: root.pal
        x: Math.min(card.x + card.width + root.sideGap, root.width - root.sideEdge - panelW); y: card.y; height: card.height
        shown: root.open
        key: root.sec
        title: ({ layout: "Layout", parts: "Parts", pieces: "Pieces", widgets: "Widgets", look: "Look" })[root.sec] || ""
        onClosed: root.closed()

        // ---- layout
        ColumnLayout {
            visible: root.sec === "layout"
            Layout.fillWidth: true
            spacing: 12
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Text {
                    Layout.fillWidth: true
                    text: "Same for the lock screen and the login screen"
                    wrapMode: Text.WordWrap
                    color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; font.weight: Font.Medium
                }
                Toggle { pal: root.pal; on: root.same; onToggled: root.setSame(!root.same) }
            }
            Flow {
                visible: !root.same
                Layout.fillWidth: true
                spacing: 8
                Chip { pal: root.pal; implicitHeight: 30; label: "Editing the login screen"; on: root.edit === "login"; onClicked: root.edit = "login" }
                Chip { pal: root.pal; implicitHeight: 30; label: "Editing the lock screen"; on: root.edit === "lock"; onClicked: root.edit = "lock" }
            }
            Flow {
                Layout.fillWidth: true
                spacing: 10
                Repeater {
                    model: LL.ids
                    delegate: Column {
                        id: lc
                        required property string modelData
                        spacing: 5
                        LoginThumb { pal: root.pal; kind: lc.modelData; on: root.layoutId === lc.modelData; onClicked: root.setLayout(lc.modelData) }
                        Text { text: LL.names[lc.modelData]; color: root.layoutId === lc.modelData ? root.pal.accent : root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap + 1; font.weight: Font.Medium }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Text { Layout.fillWidth: true; text: "Stars"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; font.weight: Font.Medium }
                Toggle { pal: root.pal; on: root.starsOn; onToggled: root.put("starsLock", !root.starsOn) }
            }
            Text {
                Layout.fillWidth: true
                text: LL.blurbs[root.layoutId]
                wrapMode: Text.WordWrap
                color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap + 1
            }
        }

        // ---- parts
        ColumnLayout {
            visible: root.sec === "parts"
            Layout.fillWidth: true
            spacing: 8
            Text {
                Layout.fillWidth: true
                visible: root.layoutId === "classic" && root.lockSide
                text: "The classic lock screen has its own switches (Settings > Lock screen). Pick another layout to choose its parts here."
                wrapMode: Text.WordWrap
                color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap + 1
            }
            Text {
                Layout.fillWidth: true
                visible: root.layoutId === "classic" && !root.lockSide
                text: "For Classic these are the older Login screen switches (Settings > Login screen)."
                wrapMode: Text.WordWrap
                color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap + 1
            }
            Repeater {
                model: (root.layoutId === "classic" && root.lockSide) ? [] : LL.partIds.filter(function (k) {
                    return LL.usesPart(root.layoutId, k) && !(root.lockSide && (k === "session" || k === "keyboard" || k === "fingerprint"))
                })
                delegate: RowLayout {
                    id: pr
                    required property string modelData
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: LL.partNames[pr.modelData]
                        color: root.parts[pr.modelData] ? root.pal.text : root.pal.muted
                        font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; font.weight: Font.Medium
                    }
                    Chip { pal: root.pal; implicitHeight: 28; label: root.parts[pr.modelData] ? "Shown" : "Hidden"; on: root.parts[pr.modelData]; onClicked: root.togglePart(pr.modelData) }
                }
            }
        }


        // ---- pieces ("Your own")
        ColumnLayout {
            visible: root.sec === "pieces"
            Layout.fillWidth: true
            spacing: 12
            // the picked piece
            ColumnLayout {
                id: cur
                visible: root.pickItem !== null
                Layout.fillWidth: true
                spacing: 10
                readonly property var it: root.pickItem ? root.pickItem : ({ kind: "", id: "" })
                readonly property string k: it.kind
                readonly property bool isText: ["clock", "date", "greeting", "name", "status", "session", "keyboard", "wifi", "battery", "label"].indexOf(k) >= 0
                Text {
                    Layout.fillWidth: true
                    text: LL.kindNames[cur.k] || ""
                    color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody + 1; font.weight: Font.Medium
                }
                // your own text
                Rectangle {
                    visible: cur.k === "label"
                    Layout.fillWidth: true
                    implicitHeight: 32
                    radius: 8
                    color: root.pal.field
                    border.width: 1; border.color: lblIn.activeFocus ? root.pal.lineFocus : root.pal.lineSoft
                    TextInput {
                        id: lblIn
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 10; rightMargin: 10 }
                        color: root.pal.text; selectionColor: Qt.alpha(root.pal.accent, 0.45)
                        font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody
                        maximumLength: 60; clip: true; selectByMouse: true
                        function sync() { if (!activeFocus) text = (root.pickItem && root.pickItem.kind === "label") ? (root.pickItem.text || "") : "" }
                        Component.onCompleted: sync()
                        Connections { target: root; function onPickIdChanged() { lblIn.sync() } function onItemsNowChanged() { lblIn.sync() } }
                        onActiveFocusChanged: root.typing = activeFocus
                        onTextEdited: lblT.restart()
                        Keys.onEscapePressed: root.forceActiveFocus()
                        Keys.onReturnPressed: root.forceActiveFocus()
                        Timer { id: lblT; interval: 400; onTriggered: if (root.pickItem && root.pickItem.kind === "label") root.patchPiece(root.pickId, { text: lblIn.text }) }
                    }
                }
                // the nine spots as a small screen, like the Widget builder's Place tab: one click puts the piece there
                Rectangle {
                    id: spotBox
                    visible: cur.k !== ""
                    Layout.alignment: Qt.AlignHCenter
                    width: 240; height: 150; radius: 14
                    color: Qt.alpha(root.pal.bg, 0.5)
                    border.width: root.pal.calm ? 0 : 1; border.color: root.pal.lineSoft
                    readonly property var xs: [0.12, 0.5, 0.88]
                    readonly property var ys: [0.1, 0.5, 0.9]
                    Grid {
                        anchors.fill: parent; anchors.margins: 10
                        columns: 3; spacing: 6
                        Repeater {
                            model: 9
                            delegate: Rectangle {
                                id: sp
                                required property int index
                                readonly property real sx: spotBox.xs[index % 3]
                                readonly property real sy: spotBox.ys[Math.floor(index / 3)]
                                readonly property bool here: cur.k !== "" && Math.abs(cur.it.x - sx) < 0.07 && Math.abs(cur.it.y - sy) < 0.07
                                width: (240 - 20 - 12) / 3; height: (150 - 20 - 12) / 3; radius: 9
                                color: here ? Qt.alpha(root.pal.accent, 0.3) : (spm.containsMouse ? Qt.alpha(root.pal.accent, 0.25) : Qt.alpha(root.pal.surface, 0.55))
                                border.width: 1; border.color: (here || spm.containsMouse) ? Qt.alpha(root.pal.accent, 0.6) : "transparent"
                                Rectangle { anchors.centerIn: parent; width: 14; height: 6; radius: 3; color: (sp.here || spm.containsMouse) ? root.pal.accent : Qt.alpha(root.pal.muted, 0.6) }
                                MouseArea { id: spm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.patchPiece(root.pickId, { x: sp.sx, y: sp.sy }) }
                            }
                        }
                    }
                }
                NbSlider {
                    Layout.fillWidth: true; pal: root.pal; label: cur.k === "line" ? "Thickness" : "Size"; from: 40; to: 300; step: 5; unit: " %"
                    visible: cur.k !== ""
                    value: Math.round((cur.it.scale || 1) * 100)
                    onPicked: v => root.patchPiece(root.pickId, { scale: Math.round(v) / 100 })
                }
                NbSlider {
                    Layout.fillWidth: true; pal: root.pal; label: "Width"; from: cur.k === "line" ? 2 : 10; to: 70; step: 2; unit: " %"
                    visible: cur.k === "password" || cur.k === "line"
                    value: Math.round((cur.it.w || 0.2) * 100)
                    onPicked: v => root.patchPiece(root.pickId, { w: Math.round(v) / 100 })
                }
                NbSlider {
                    Layout.fillWidth: true; pal: root.pal; label: "Opacity"; from: 20; to: 100; step: 5; unit: " %"
                    visible: cur.k !== ""
                    value: Math.round((cur.it.opacity || 1) * 100)
                    onPicked: v => root.patchPiece(root.pickId, { opacity: Math.round(v) / 100 })
                }
                Flow {
                    visible: cur.k === "password"
                    Layout.fillWidth: true
                    spacing: 8
                    Chip { pal: root.pal; implicitHeight: 28; label: "Pill"; on: cur.it.variant !== "line"; onClicked: root.patchPiece(root.pickId, { variant: "pill" }) }
                    Chip { pal: root.pal; implicitHeight: 28; label: "Underline"; on: cur.it.variant === "line"; onClicked: root.patchPiece(root.pickId, { variant: "line" }) }
                }
                Flow {
                    visible: cur.k === "power"
                    Layout.fillWidth: true
                    spacing: 8
                    Chip { pal: root.pal; implicitHeight: 28; label: "In a row"; on: cur.it.dir !== "column"; onClicked: root.patchPiece(root.pickId, { dir: "row" }) }
                    Chip { pal: root.pal; implicitHeight: 28; label: "In a column"; on: cur.it.dir === "column"; onClicked: root.patchPiece(root.pickId, { dir: "column" }) }
                }
                Text { visible: cur.isText || cur.k === "power" || cur.k === "line"; text: "Colour"; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap + 1 }
                Flow {
                    visible: cur.isText || cur.k === "power" || cur.k === "line"
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: [{ k: "text", t: "Text" }, { k: "accent", t: "Accent" }, { k: "accent2", t: "Accent 2" }, { k: "muted", t: "Quiet" }]
                        delegate: Chip { required property var modelData; pal: root.pal; implicitHeight: 28; label: modelData.t; on: cur.it.color === modelData.k; onClicked: root.patchPiece(root.pickId, { color: modelData.k }) }
                    }
                }
                Text { visible: cur.isText || cur.k === "power" || cur.k === "password"; text: "Font"; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap + 1 }
                Flow {
                    visible: cur.isText || cur.k === "power" || cur.k === "password"
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: [{ k: "sans", t: "Sans" }, { k: "serif", t: "Serif" }, { k: "mono", t: "Mono" }]
                        delegate: Chip { required property var modelData; pal: root.pal; implicitHeight: 28; label: modelData.t; on: cur.it.font === modelData.k; onClicked: root.patchPiece(root.pickId, { font: modelData.k }) }
                    }
                }
                Flow {
                    visible: cur.isText || cur.k === "power"
                    Layout.fillWidth: true
                    spacing: 8
                    Chip { visible: cur.isText; pal: root.pal; implicitHeight: 28; label: "Italic"; on: cur.it.italic === true; onClicked: root.patchPiece(root.pickId, { italic: !(cur.it.italic === true) }) }
                    Chip { visible: cur.isText; pal: root.pal; implicitHeight: 28; label: "Bold"; on: cur.it.bold === true; onClicked: root.patchPiece(root.pickId, { bold: !(cur.it.bold === true) }) }
                    Chip { pal: root.pal; implicitHeight: 28; label: "CAPITALS"; on: cur.it.caps === true; onClicked: root.patchPiece(root.pickId, { caps: !(cur.it.caps === true) }) }
                }
                Flow {
                    visible: cur.k !== ""
                    Layout.fillWidth: true
                    spacing: 8
                    Chip { pal: root.pal; implicitHeight: 28; label: "Centre left-right"; onClicked: root.patchPiece(root.pickId, { x: 0.5 }) }
                    Chip { pal: root.pal; implicitHeight: 28; label: "Centre up-down"; onClicked: root.patchPiece(root.pickId, { y: 0.5 }) }
                    Chip { visible: cur.k !== "password"; pal: root.pal; implicitHeight: 28; danger: true; label: "Delete"; onClicked: root.removePiece(root.pickId) }
                }
            }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: root.pal.lineSoft; visible: root.pickItem !== null }
            Text { text: "Start from"; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap + 1 }
            Flow {
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: LL.starterIds
                    delegate: Chip { required property string modelData; pal: root.pal; implicitHeight: 28; label: LL.starterNames[modelData]; onClicked: root.startFrom(modelData) }
                }
                Chip { pal: root.pal; implicitHeight: 28; label: "Undo"; visible: root.undoStack.length > 0; onClicked: root.undo() }
            }
            Text { text: "On the screen"; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap + 1 }
            Repeater {
                model: root.shownItems
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    readonly property bool sel: root.pickId === modelData.id
                    Layout.fillWidth: true
                    implicitHeight: 32
                    radius: 8
                    color: sel ? Qt.alpha(root.pal.accent, 0.16) : (rma.containsMouse ? root.pal.fillHover : "transparent")
                    border.width: sel ? 1 : 0; border.color: Qt.alpha(root.pal.accent, 0.4)
                    Text {
                        anchors { left: parent.left; leftMargin: 10; right: delBtn.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                        elide: Text.ElideRight
                        text: root.pieceTitle(row.modelData)
                        color: row.sel ? root.pal.text : root.pal.muted
                        font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; font.weight: row.sel ? Font.Medium : Font.Normal
                    }
                    MouseArea { id: rma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.pickId = (row.sel ? "" : row.modelData.id) }
                    Rectangle {
                        id: delBtn
                        width: 26; height: 26; radius: 13
                        anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                        visible: row.modelData.kind !== "password"
                        color: dma.containsMouse ? Qt.alpha(root.pal.bad, 0.18) : "transparent"
                        Text { anchors.centerIn: parent; text: "\u2715"; color: dma.containsMouse ? root.pal.bad : root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12 }
                        MouseArea { id: dma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.removePiece(row.modelData.id) }
                    }
                    Text {
                        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        visible: row.modelData.kind === "password"
                        text: "always there"
                        color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap
                    }
                }
            }

        }

        // ---- widgets (lock screen)
        ColumnLayout {
            visible: root.sec === "widgets"
            Layout.fillWidth: true
            spacing: 12
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text { Layout.fillWidth: true; text: "Show my widgets"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; font.weight: Font.Medium }
                Toggle { pal: root.pal; on: root.lockWidgetsOn; onToggled: root.put("lockDeskWidgetsOn", !root.lockWidgetsOn) }
            }
            RowLayout {
                visible: root.layoutId === "classic"
                Layout.fillWidth: true
                spacing: 10
                Text { Layout.fillWidth: true; text: "Built-in row (battery, Wi-Fi, media)"; elide: Text.ElideRight; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; font.weight: Font.Medium }
                Toggle { pal: root.pal; on: root.flag("lockWidgets", false); onToggled: root.put("lockWidgets", !root.flag("lockWidgets", false)) }
            }
            Text {
                Layout.fillWidth: true
                text: "Drag a widget from the tray under the picture and drop it where you want it. Drag to move, the round dot or the mouse wheel resizes, right-click for its menu."
                wrapMode: Text.WordWrap
                color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap + 1
            }
            ActionChip { Layout.fillWidth: true; pal: root.pal; label: "Widget builder (how each one looks)"; onClicked: root.openWidgets() }
        }

        // ---- look
        ColumnLayout {
            visible: root.sec === "look"
            Layout.fillWidth: true
            spacing: 10
            NbSlider {
                Layout.fillWidth: true; pal: root.pal; label: "Clock size"; from: 60; to: 150; step: 5; unit: " %"
                visible: root.newLayout && !root.isCustom
                value: Math.round(root.lookv.clockScale * 100)
                onPicked: v => root.setLook("clockScale", Math.round(v) / 100)
            }
            NbSlider {
                Layout.fillWidth: true; pal: root.pal; label: "Dim the background"; from: 0; to: 90; step: 5; unit: " %"
                visible: root.newLayout
                value: Math.round(root.dimV * 100)
                onPicked: v => root.setLook("dim", Math.round(v) / 100)
            }
            Flow {
                visible: root.newLayout && root.lookv.dim >= 0
                Layout.fillWidth: true
                Chip { pal: root.pal; implicitHeight: 28; label: "Back to this layout's own dimming"; onClicked: root.setLook("dim", -1) }
            }
            Text { text: "Background"; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap + 1 }
            Flow {
                Layout.fillWidth: true
                spacing: 8
                Chip { pal: root.pal; implicitHeight: 30; label: "Sky"; on: root.bgV === "sky"; onClicked: root.setBg("sky") }
                Chip { pal: root.pal; implicitHeight: 30; label: "Wallpaper"; on: root.bgV === "wallpaper"; onClicked: root.setBg("wallpaper") }
                Chip { pal: root.pal; implicitHeight: 30; label: "Solid"; on: root.bgV === "solid"; onClicked: root.setBg("solid") }
            }
            NbSlider {
                Layout.fillWidth: true; pal: root.pal; label: "Blur"; from: 4; to: 64; unit: " px"
                visible: root.bgV === "wallpaper"
                value: Math.round(root.blurV)
                onPicked: v => root.setBlur(Math.round(v))
            }
            NbSlider {
                Layout.fillWidth: true; pal: root.pal; label: "Tint"; from: 0; to: 95; unit: " %"
                visible: root.bgV === "wallpaper"
                value: root.tintV * 100
                onPicked: v => root.putLive("lockTint", v / 100)
            }
            Chip { pal: root.pal; implicitHeight: 30; label: "Stars"; on: root.starsOn; onClicked: root.put("starsLock", !root.starsOn) }
            // the lock screen's own switches (they were the Lock screen builder's Stars and splash / Users sections)
            RowLayout {
                visible: root.lockSide
                Layout.fillWidth: true
                spacing: 10
                Text { Layout.fillWidth: true; text: "Splash when it locks"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
                Toggle { pal: root.pal; on: root.flag("splashLock", true); onToggled: root.put("splashLock", !root.flag("splashLock", true)) }
            }
            RowLayout {
                visible: root.lockSide
                Layout.fillWidth: true
                spacing: 10
                Text { Layout.fillWidth: true; text: "Splash when you unlock"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
                Toggle { pal: root.pal; on: root.flag("splashUnlock", true); onToggled: root.put("splashUnlock", !root.flag("splashUnlock", true)) }
            }
            RowLayout {
                visible: root.lockSide
                Layout.fillWidth: true
                spacing: 10
                Text { Layout.fillWidth: true; text: "Switch user button"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
                Toggle { pal: root.pal; on: root.flag("lockSwitch", false); onToggled: root.put("lockSwitch", !root.flag("lockSwitch", false)) }
            }
            Text {
                Layout.fillWidth: true
                visible: root.lockSide && (!root.starsMaster || !root.splashMaster)
                text: (!root.starsMaster ? "The constellations need their master switch (Settings > Appearance > Constellations). " : "") + (!root.splashMaster ? "The splash needs the Splash animation switch (Settings > Lock screen)." : "")
                wrapMode: Text.WordWrap
                color: root.pal.warn; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap
            }
            Text {
                Layout.fillWidth: true
                text: root.same ? "The background and the stars are the same on the lock screen and the login screen." : (root.lockSide ? "The lock screen's own background." : "The login screen's own background (the lock screen keeps its own).")
                wrapMode: Text.WordWrap
                color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap
            }
        }
    }
}
