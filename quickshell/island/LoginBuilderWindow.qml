import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "LoginLayouts.js" as LL
import "LoginCustom.js" as LC

// CUSTOM layout: the Elements section lists the eleven pieces (show / hide each), and the picked piece can be restyled (size, font, colour, opacity, capitals,
// box style) and DRAGGED in the preview, like the lock-screen widgets; it snaps to the centre lines, and to a grid if you turn that on.
// The Login screen builder (Desktop builder's header: Desktop | Lock screen | Login screen). The preview on the LEFT is the real layout code
// (LoginLayer.qml + LoginState.qml, the same files the lock screen and the login manager run) with the people "nex", "sam" and "guest" and your
// real wallpaper; the sections are a vertical rail on the RIGHT (Layout / Parts / Look) that open a panel beside the window, the window and the
// panel centred on the screen as one pair. Three equal gaps: edge | preview | menu | edge.
//   "Same for the lock screen and the login screen" (on by default): one layout + parts + look for both. Off: each has its own (an
//   "Editing" switch picks which one the window shows).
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
    signal changed(string key, var value)
    signal closed()
    signal tabPicked(string k)
    signal targetPicked(string t)         // desktop | lock: Settings.qml closes this window and opens the Desktop builder on that screen
    signal syncRequested()
    property string sec: ""
    property string edit: "login"         // which screen the window shows while "Same" is off: login | lock

    // ---------------------------------------------------------------- what is being edited
    readonly property bool same: opt.loginSame !== false
    readonly property string who: same ? "login" : edit
    readonly property bool lockSide: who === "lock"
    readonly property string layoutId: LL.layout(opt, who)
    readonly property var parts: LL.parts(opt, who)
    readonly property var lookv: LL.look(opt, who)
    readonly property real dimV: LL.dimOf(opt, who)
    readonly property bool newLayout: layoutId !== "classic"
    readonly property bool isCustom: layoutId === "custom"
    readonly property var cust: LL.custom(opt, who)
    property string sel: "clock"
    property bool snap: false
    function setEl(id, patch) { var r = LL.setElement(opt, who, id, patch); put(r[0], r[1]) }
    function moveEl(id, fx, fy) {
        var x = Math.max(0, Math.min(1, fx)), y = Math.max(0, Math.min(1, fy))
        if (snap) { x = Math.round(x * 40) / 40; y = Math.round(y * 40) / 40 }
        if (Math.abs(x - 0.5) < 0.012) x = 0.5
        if (Math.abs(y - 0.5) < 0.012) y = 0.5
        setEl(id, { x: Math.round(x * 1000) / 1000, y: Math.round(y * 1000) / 1000 })
    }
    onIsCustomChanged: if (!isCustom && sec === "elements") sec = ""
    function put(k, v) { root.changed(k, v) }
    function setLayout(id) { put(LL.srcOf(opt, who) + "Layout", id) }
    function togglePart(k) { var r = LL.setPart(opt, who, k, !parts[k]); put(r[0], r[1]) }
    function setLook(k, v) { var r = LL.setLook(opt, who, k, v); put(r[0], r[1]) }
    function setSame(on) {
        if (!on && (opt.lockLayout === undefined || opt.lockLayout === "classic") && opt.lockParts === undefined && opt.lockLook === undefined) {
            put("lockLayout", LL.layout(opt, "login")); put("lockParts", opt.loginParts || ({})); put("lockLook", opt.loginLook || ({})); put("lockCustom", opt.loginCustom || ({}))
        }
        put("loginSame", on)
        root.edit = "login"
    }
    function resetAll() {
        put("loginLayout", "classic"); put("loginParts", ({})); put("loginLook", ({}))
        put("lockLayout", "classic"); put("lockParts", ({})); put("lockLook", ({})); put("loginCustom", ({})); put("lockCustom", ({}))
        put("loginSame", true)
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
    onLockSideChanged: { pIdx = 0; ls.menu = "" }
    LoginState {
        id: ls
        pal: root.pal
        layout: root.layoutId
        parts: root.parts
        custom: root.cust
        editing: root.isCustom && root.sec === "elements"
        selected: root.sel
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
        hint: root.lockSide ? "" : "Good evening"
        wifiName: "Home-5G"; batText: "87%"
        kbText: root.lockSide ? "" : "us · de"
        menuTitle: menu === "user" ? "Log in as" : "Desktop"
        menuItems: {
            var o = []
            if (menu === "user") for (var i = 0; i < root.people.length; i++) o.push({ label: root.people[i].label, sub: "", showPic: true, initial: root.people[i].label.charAt(0).toUpperCase(), current: i === root.pIdx })
            else if (menu === "session") for (var k = 0; k < root.sessionsDemo.length; k++) o.push({ label: root.sessionsDemo[k], sub: "", showPic: false, current: k === root.sIdx })
            return o
        }
        onElementPicked: id => root.sel = id
        onElementMoved: (id, fx, fy) => root.moveEl(id, fx, fy)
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
    onOpenChanged: { if (open) { sec = ""; now = new Date(); pIdx = 0; ls.menu = ""; Qt.callLater(function () { root.forceActiveFocus() }) } }
    Component.onCompleted: if (open) Qt.callLater(function () { root.forceActiveFocus() })
    Keys.onPressed: function (e) { if (e.key === Qt.Key_Escape) { if (root.sec !== "") root.sec = ""; else root.closed(); e.accepted = true } }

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
        width: Math.min(parent.width - root.pal.bwSideGap * 2, root.pal.bwMaxW)
        height: Math.min(parent.height - root.pal.bwVertGap, root.pal.bwMaxH)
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
                title: "Login screen builder"
                sub: LL.names[root.layoutId] + "  ·  " + (root.same ? "login + lock screen" : (root.lockSide ? "lock screen" : "login screen"))
                leading: [
                    SegSwitch {
                        pal: root.pal
                        options: [{ k: "desktop", t: "Desktop" }, { k: "lock", t: "Lock screen" }, { k: "login", t: "Login screen" }]
                        current: "login"
                        onPicked: k => { if (k !== "login") root.targetPicked(k) }
                    },
                    CalmIconBtn { pal: root.pal; glyph: 0xF0450; tip: "Reset both screens to the classic look"; onClicked: root.resetAll() }
                ]
                onClosed: root.closed()
            }

            BuilderTabs { pal: root.pal; current: "desktop"; onPicked: k => root.tabPicked(k) }

            Item {
                id: stage
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                // three equal gaps: stage edge | preview | menu | stage edge
                readonly property real railW: 184
                readonly property real availW: width - 3 * 28 - railW
                readonly property real availH: height - 56 - 26 - 34

                Rectangle {
                    anchors.fill: parent
                    radius: root.pal.rLg
                    color: Qt.alpha(root.pal.bg, 0.55)
                    border.width: root.pal.calm ? 0 : 1
                    border.color: root.pal.lineTint
                }
                NbCap { pal: root.pal; anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.margins: 16; text: root.pal.cap("PREVIEW") }

                // the screen at its real shape; the real layout runs at the real size inside and is scaled down
                Item {
                    id: scr
                    readonly property real ratio: Math.max(0.5, root.width) / Math.max(0.5, root.height)
                    width: Math.max(60, Math.min(stage.availW, stage.availH * ratio))
                    height: width / ratio
                    x: Math.round((stage.width - width - stage.railW) / 3)
                    y: Math.round((stage.height - height - 34) / 2)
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
                        LoginLayer { anchors.fill: parent; host: ls }
                        LoginClassicMock { anchors.fill: parent; visible: !root.newLayout; host: ls }
                    }
                    Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: root.pal.lineTint }
                }

                // what happens to a change
                Row {
                    x: scr.x; y: scr.y + scr.height + 8
                    spacing: 12
                    height: 28
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.lockSide ? "Lock screen: applies at once" : (root.same ? "Lock screen: at once  ·  login screen: applies at the next login" : "Applies at the next login")
                        color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap + 1
                    }
                    ActionChip { visible: !root.lockSide; pal: root.pal; implicitHeight: 28; label: "Sync now"; doneLabel: "Synced"; onClicked: root.syncRequested() }
                }

                SecRail {
                    pal: root.pal
                    vertical: true
                    x: Math.round(scr.x * 2 + scr.width)
                    y: Math.round(scr.y + (scr.height - height) / 2)
                    items: [{ k: "layout", t: "Layout", g: 0xF0570 }, root.isCustom ? { k: "elements", t: "Elements", g: 0xF0331 } : { k: "parts", t: "Parts", g: 0xF0331 }, { k: "look", t: "Look", g: 0xF06B0 }]
                    current: root.sec
                    onPicked: k => root.sec = (root.sec === k ? "" : k)
                }
            }
        }
    }

    BuilderPanel {
        id: panel
        pal: root.pal
        x: Math.min(card.x + card.width + root.sideGap, root.width - root.sideEdge - panelW); y: card.y; height: card.height
        shown: root.sec !== ""
        key: root.sec
        title: ({ layout: "Layout", parts: "Parts", elements: "Elements", look: "Look" })[root.sec] || ""
        onClosed: root.sec = ""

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
            Text {
                Layout.fillWidth: true
                text: LL.blurbs[root.layoutId]
                wrapMode: Text.WordWrap
                color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap + 1
            }
            Text {
                Layout.fillWidth: true
                visible: root.lockSide || root.same
                text: "The lock screen has no desktop (session) or keyboard layouts to show, so those parts are only on the login screen."
                wrapMode: Text.WordWrap
                color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap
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

        // ---- elements (the Custom layout)
        ColumnLayout {
            visible: root.sec === "elements"
            Layout.fillWidth: true
            spacing: 8
            Text {
                Layout.fillWidth: true
                text: "Drag a piece in the preview to move it, or pick it here to restyle it. Show or hide each piece with its switch."
                wrapMode: Text.WordWrap
                color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap + 1
            }
            Repeater {
                model: LC.ids.filter(function (k) { return !(root.lockSide && LC.loginOnly.indexOf(k) >= 0) })
                delegate: RowLayout {
                    id: er
                    required property string modelData
                    Layout.fillWidth: true
                    spacing: 8
                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: 30; radius: 8
                        color: root.sel === er.modelData ? Qt.alpha(root.pal.accent, 0.18) : (ema.containsMouse ? Qt.alpha(root.pal.text, 0.06) : "transparent")
                        border.width: root.sel === er.modelData ? 1 : 0; border.color: root.pal.accent
                        Text {
                            anchors.left: parent.left; anchors.leftMargin: 10; anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight; text: LC.labels[er.modelData]
                            color: root.cust[er.modelData].on ? root.pal.text : root.pal.muted
                            font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; font.weight: Font.Medium
                        }
                        MouseArea { id: ema; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.sel = er.modelData }
                    }
                    Chip { pal: root.pal; implicitHeight: 28; label: root.cust[er.modelData].on ? "Shown" : "Hidden"; on: root.cust[er.modelData].on; onClicked: { root.sel = er.modelData; root.setEl(er.modelData, { on: !root.cust[er.modelData].on }) } }
                }
            }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: root.pal.line }
            Text {
                text: "Editing: " + LC.labels[root.sel]
                color: root.pal.accent; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; font.weight: Font.Medium
            }
            NbSlider {
                Layout.fillWidth: true; pal: root.pal; label: "Size"; unit: " %"; step: 5
                visible: LC.props[root.sel].indexOf("s") >= 0
                from: root.sel === "field" ? 60 : 40; to: root.sel === "field" ? 250 : 400
                value: Math.round(root.cust[root.sel].s * 100)
                onPicked: v => root.setEl(root.sel, { s: Math.round(v) / 100 })
            }
            NbSlider {
                Layout.fillWidth: true; pal: root.pal; label: "Opacity"; unit: " %"; from: 20; to: 100; step: 5
                visible: LC.props[root.sel].indexOf("o") >= 0
                value: Math.round(root.cust[root.sel].o * 100)
                onPicked: v => root.setEl(root.sel, { o: Math.round(v) / 100 })
            }
            Flow {
                visible: LC.props[root.sel].indexOf("font") >= 0
                Layout.fillWidth: true; spacing: 8
                Chip { pal: root.pal; implicitHeight: 28; label: "Sans"; on: root.cust[root.sel].font === "ui"; onClicked: root.setEl(root.sel, { font: "ui" }) }
                Chip { pal: root.pal; implicitHeight: 28; label: "Serif"; on: root.cust[root.sel].font === "serif"; onClicked: root.setEl(root.sel, { font: "serif" }) }
                Chip { pal: root.pal; implicitHeight: 28; label: "Mono"; on: root.cust[root.sel].font === "mono"; onClicked: root.setEl(root.sel, { font: "mono" }) }
            }
            Flow {
                visible: LC.props[root.sel].indexOf("col") >= 0
                Layout.fillWidth: true; spacing: 8
                Chip { pal: root.pal; implicitHeight: 28; label: "Text colour"; on: root.cust[root.sel].col === "text"; onClicked: root.setEl(root.sel, { col: "text" }) }
                Chip { pal: root.pal; implicitHeight: 28; label: "Accent"; on: root.cust[root.sel].col === "accent"; onClicked: root.setEl(root.sel, { col: "accent" }) }
                Chip { pal: root.pal; implicitHeight: 28; label: "Quiet"; on: root.cust[root.sel].col === "muted"; onClicked: root.setEl(root.sel, { col: "muted" }) }
            }
            Flow {
                Layout.fillWidth: true; spacing: 8
                Chip { visible: LC.props[root.sel].indexOf("up") >= 0; pal: root.pal; implicitHeight: 28; label: "CAPITALS"; on: root.cust[root.sel].up; onClicked: root.setEl(root.sel, { up: !root.cust[root.sel].up }) }
                Chip { visible: LC.props[root.sel].indexOf("it") >= 0; pal: root.pal; implicitHeight: 28; label: "Italic"; on: root.cust[root.sel].it; onClicked: root.setEl(root.sel, { it: !root.cust[root.sel].it }) }
                Chip { visible: LC.props[root.sel].indexOf("v") >= 0; pal: root.pal; implicitHeight: 28; label: "Round box"; on: root.cust[root.sel].v === "pill"; onClicked: root.setEl(root.sel, { v: "pill" }) }
                Chip { visible: LC.props[root.sel].indexOf("v") >= 0; pal: root.pal; implicitHeight: 28; label: "Underline"; on: root.cust[root.sel].v === "line"; onClicked: root.setEl(root.sel, { v: "line" }) }
            }
            Flow {
                Layout.fillWidth: true; spacing: 8
                Chip { pal: root.pal; implicitHeight: 28; label: "Snap to a grid"; on: root.snap; onClicked: root.snap = !root.snap }
                Chip { pal: root.pal; implicitHeight: 28; label: "Put this piece back"; onClicked: root.setEl(root.sel, LC.def(root.sel)) }
                Chip { pal: root.pal; implicitHeight: 28; label: "Reset all pieces"; onClicked: root.put(LL.srcOf(root.opt, root.who) + "Custom", ({})) }
            }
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
            Chip { pal: root.pal; implicitHeight: 30; label: "Stars"; on: root.starsOn; onClicked: root.put("starsLock", !root.starsOn) }
            Text {
                Layout.fillWidth: true
                text: root.same ? "The background and the stars are the same on the lock screen and the login screen." : (root.lockSide ? "The lock screen's own background." : "The login screen's own background (the lock screen keeps its own).")
                wrapMode: Text.WordWrap
                color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap
            }
        }
    }
}
