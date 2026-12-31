import QtQuick
import QtQuick.Layouts
import "NotifLayout.js" as NL
import "Greys.js" as Greys

// The notification box builder window (Settings > Panels & notifications > Notification box builder > "Open ..."). A dimmed overlay
// with one card on it.
//   Left:   the real notification box (NotifSurface.qml, the same one the screen uses) filled with sample notifications. Everything
//           you change on the right shows here at once; buttons and the ✕ on the sample notifications work, nothing real is touched.
//   Right:  the look of the list, the parts of the box (on / off, up / down), the constellations and stars, spacing and shape.
//           Only how the box LOOKS is built here; where it sits and what wakes it is set in the Desktop builder (Boxes).
// Every change is saved and shown on the real box at once.
Item {
    id: root
    property var pal
    property bool open: false
    property var layout: null                  // opt.notifLayout (anything: it is cleaned up here)
    property string look: "grouped"              // opt.notifStyle
    property string sysmode: ""
    property var starData: null
    property bool profileStars: true
    property bool stars: true                  // Settings > Constellations: the constellations in the notification centre
    signal edited(var layout)
    signal lookChosen(string look)
    signal closed()
    signal tabPicked(string k)        // the tab strip: Settings.qml (switchBuilder) opens that builder
    property string wallpaperPath: ""        // the wallpaper in use (shell.qml): the preview shows the box over it
    property string spot: "tr"                 // the corner the box opens from (Desktop builder: boxSpots.notif); shown only, not changed here
    property string sec: ""                    // the section whose side panel is open

    readonly property var cur: NL.normalize(layout)
    // the same test the box uses: a band with no constellation to draw is left out
    readonly property bool skyEmpty: !(sysmode === "lockdown" || sysmode === "stealth" || (profileStars && starData !== null && starData !== undefined))

    // ---------------------------------------------------------------- sample notifications
    property real now: Date.now()
    property real t0: Date.now()
    property var removed: ({})
    property bool sampleDnd: false
    function mk(id, app, title, body, urg, agoS, acts) {
        return { id: id, appName: app, summary: title, body: body, appIcon: "", image: "", urgency: urg, desktopEntry: "", actions: acts,
                 transient: false, ago: agoS, dismiss: function () {}, expire: function () {} }
    }
    readonly property var sampleAll: [
        mk(1, "notify-send", "Hello", "This is a test notification on Halcyon", 1, 5, []),
        mk(2, "Discord", "Aarav", "did you push the fix for the lock screen?", 1, 120, [{ identifier: "reply", text: "Reply", invoke: function () {} }]),
        mk(3, "Discord", "Dev server", "Nex, the build is green", 1, 540, []),
        mk(4, "Halcyon", "Gaming mode", "On. Helpers are stopped until you turn it off.", 1, 840, []),
        mk(5, "Pacman", "12 updates available", "linux, mesa, quickshell and 9 more", 1, 3600, []),
        mk(6, "Battery", "Battery low", "9% left. Plug in to keep working.", 2, 7200, [])
    ]
    readonly property var shown: sampleAll.filter(function (n) { return !removed[n.id] })
    readonly property var arrivedMap: {
        var m = {}
        for (var i = 0; i < sampleAll.length; i++) m[sampleAll[i].id] = t0 - sampleAll[i].ago * 1000
        return m
    }
    QtObject {
        id: sample
        property var history: root.shown
        property var arrived: root.arrivedMap
        property string avatar: ""
        property bool usePfp: false
        property string iconMode: "symbol"
        property bool dnd: root.sampleDnd
    }
    Pending { id: resetPend }
    function resetBox() {
        resetPend.flush()
        var old = root.layout
        root.edited(NL.defaults())
        resetPend.ask("notif", "Box reset", function () {}, function () { root.edited(old) })
    }
    Timer { interval: 30000; running: root.open; repeat: true; onTriggered: root.now = Date.now() }

    // ---------------------------------------------------------------- the window
    opacity: open ? 1 : 0
    layer.enabled: opacity > 0.01 && opacity < 0.99      // fades as one, not piece by piece
    visible: opacity > 0.01
    focus: open
    Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
    onOpenChanged: { if (open) { t0 = Date.now(); now = t0; removed = ({}); sec = ""; Qt.callLater(function () { root.forceActiveFocus() }) } }
    Component.onCompleted: if (open) Qt.callLater(function () { root.forceActiveFocus() })
    Keys.onPressed: function (e) { if (e.key === Qt.Key_Escape) { if (root.sec !== "") root.sec = ""; else root.closed(); e.accepted = true } }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(root.pal.bg, root.pal.bwScrim)
        MouseArea { anchors.fill: parent; onClicked: root.closed() }
    }



    // ---- the settings panel is its own panel beside the card: the card keeps its size (the preview is never made smaller); when the
    // two do not fit side by side the card slides left to make room, and only then does the panel overlap the card's right edge
    readonly property real sideGap: 12
    readonly property real sideEdge: 12
    readonly property real cardX0: Math.max(0, (width - card.width) / 2)
    // with a panel open the card and the panel are centred on the screen as one pair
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
        UndoBar { pal: root.pal; pending: resetPend; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 12; width: 320; z: 50 }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: root.pal.bwPad
            spacing: root.pal.bwGap

            // ---- header (WinHeader: the same in every window)
            WinHeader {
                pal: root.pal
                glyph: 0xF009A
                title: "Notification box"
                sub: root.pal.cap(root.look) + "  ·  " + root.cur.width + " px"
                leading: [
                    CalmIconBtn { pal: root.pal; glyph: 0xF099B; tip: "Restore the sample notifications"; onClicked: { root.removed = ({}); root.sampleDnd = false } },
                    CalmIconBtn { pal: root.pal; glyph: 0xF01FE; tip: "Reset the box"; onClicked: root.resetBox() }
                ]
                onClosed: root.closed()
            }

            BuilderTabs { pal: root.pal; current: "notif"; onPicked: k => root.tabPicked(k) }

            // ---- the preview takes the whole window; every section opens in a side panel over its right edge
            Item {
                id: stage
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                // the screen is as big as the free space allows; the panel takes its share while it is open
                // three equal gaps: stage edge | preview | menu | stage edge
                readonly property real railW: 184
                readonly property real availW: width - 3 * 28 - railW
                readonly property real availH: height - 56 - 26

                Rectangle {
                    anchors.fill: parent
                    radius: root.pal.rLg
                    color: Qt.alpha(root.pal.bg, 0.55)
                    border.width: root.pal.calm ? 0 : 1
                    border.color: root.pal.lineTint
                }
                NbCap { pal: root.pal; anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.margins: 16; text: root.pal.cap("PREVIEW") }

                // the screen, at its real shape; the box sits on it where it will open
                Item {
                    id: scr
                    readonly property real ratio: Math.max(0.5, root.width) / Math.max(0.5, root.height)
                    width: Math.max(60, Math.min(stage.availW, stage.availH * ratio))
                    height: width / ratio
                    x: Math.round((stage.width - width - stage.railW) / 3)
                    y: Math.round((stage.height - height) / 2)
                    readonly property real sc: width / Math.max(1, root.width)
                    readonly property real bw: root.cur.width * sc
                    readonly property real bh: pv.height * sc
                    readonly property bool atLeft: root.spot.charAt(1) === "l"
                    readonly property bool atBot: root.spot.charAt(0) === "b"

                    function xFor(left) { return left ? 16 * sc : width - bw - 16 * sc }
                    function yFor(v, bot, off) {
                        if (v === "middle") return (height - bh) / 2
                        var d = Math.max(4, (root.pal.boxTop + off) * sc)
                        return bot ? height - bh - d : d
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: Qt.alpha(root.pal.bg, 0.85)
                        clip: true
                        // the wallpaper under the box, so the preview looks like the desktop and not a black sheet
                        Image {
                            anchors.fill: parent
                            visible: source.toString() !== ""
                            source: (root.open && root.wallpaperPath !== "") ? "file://" + encodeURI(root.wallpaperPath).replace(/#/g, "%23").replace(/\?/g, "%3F") : ""
                            sourceSize: Qt.size(640, 400)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                        }
                        Rectangle { anchors.fill: parent; color: Greys.black; opacity: 0.25 }
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: "transparent"
                        border.width: 1
                        border.color: root.pal.lineTint
                    }

                    // the box (the real one, with sample notifications), where the Desktop builder put it; it is not moved here
                    Item {
                        id: boxWrap
                        z: 5
                        width: scr.bw
                        height: scr.bh
                        x: scr.xFor(scr.atLeft)
                        y: scr.yFor(root.cur.vpos, scr.atBot, root.cur.offY)
                        Behavior on x { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                        Behavior on y { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }

                        NotifSurface {
                            id: pv
                            pal: root.pal
                            layout: root.layout
                            src: sample
                            look: root.look
                            active: root.open
                            now: root.now
                            maxH: 640
                            stars: root.stars
                            sysmode: root.sysmode
                            starData: root.starData
                            profileStars: root.profileStars
                            x: 0; y: 0
                            transformOrigin: Item.TopLeft
                            scale: scr.sc
                            onDndRequested: on => root.sampleDnd = on
                            onClearRequested: { var m = {}; for (var i = 0; i < root.sampleAll.length; i++) m[root.sampleAll[i].id] = true; root.removed = m }
                            onDismissRequested: n => { var m = Object.assign({}, root.removed); m[n.id] = true; root.removed = m }
                            onDismissGroupRequested: items => { var m = Object.assign({}, root.removed); for (var i = 0; i < items.length; i++) m[items[i].id] = true; root.removed = m }
                        }
                    }
                }

                // the sections
                SecRail {
                    pal: root.pal
                    vertical: true
                    x: Math.round(scr.x * 2 + scr.width)
                    y: Math.round(scr.y + (scr.height - height) / 2)
                    items: [{ k: "look", t: "Look", g: 0xF0570 }, { k: "parts", t: "Parts", g: 0xF0331 }, { k: "stars", t: "Stars", g: 0xF06B0 },
                            { k: "spacing", t: "Spacing", g: 0xF062E }]
                    current: root.sec
                    onPicked: k => root.sec = (root.sec === k ? "" : k)
                }

            }
        }

        // a few stars flying over everything on the card (Settings > Look > Moving stars)
        BarStars { z: 20; anchors.fill: parent; anchors.margins: 14; pal: root.pal; count: 8; loopMs: 140000; sizeScale: 1.4; active: root.open; visible: root.open && root.movingStars }
    }

    // the settings panel of the picked section (its own panel beside the card)
    BuilderPanel {
        id: panel
        pal: root.pal
        x: Math.min(card.x + card.width + root.sideGap, root.width - root.sideEdge - panelW); y: card.y; height: card.height
        shown: root.sec !== ""
        key: root.sec
        title: ({ look: "Look of the list", parts: "Parts of the box", stars: "Constellations and stars", spacing: "Spacing and shape" })[root.sec] || ""
        onClosed: root.sec = ""

        // ---- look
        ColumnLayout {
            visible: root.sec === "look"
            Layout.fillWidth: true
            spacing: 8
            Flow {
                Layout.fillWidth: true
                spacing: 8
                Chip { pal: root.pal; implicitHeight: 30; glyph: String.fromCodePoint(0xF0331); label: "Grouped"; on: root.look === "grouped"; onClicked: root.lookChosen("grouped") }
                Chip { pal: root.pal; implicitHeight: 30; glyph: String.fromCodePoint(0xF0570); label: "Stack (obsolete)"; on: root.look === "stack"; onClicked: root.lookChosen("stack") }
                Chip { pal: root.pal; implicitHeight: 30; glyph: String.fromCodePoint(0xF0BD1); label: "Timeline (obsolete)"; on: root.look === "timeline"; onClicked: root.lookChosen("timeline") }
                Chip { pal: root.pal; implicitHeight: 30; glyph: String.fromCodePoint(0xF06B0); label: "Constellation (obsolete)"; on: root.look === "constellation"; onClicked: root.lookChosen("constellation") }
            }
        }

        // ---- parts (a row sits at its place in the order and slides there when the arrows move it)
        Item {
            id: partsBox
            visible: root.sec === "parts"
            Layout.fillWidth: true
            Layout.preferredHeight: 3 * 30 + 2 * 8
            property bool ready: false
            Component.onCompleted: Qt.callLater(function () { partsBox.ready = true })
            Repeater {
                model: NL.ids
                delegate: RowLayout {
                    id: br
                    required property string modelData
                    function posOf() { for (var i = 0; i < root.cur.blocks.length; i++) if (root.cur.blocks[i].id === modelData) return i; return 0 }
                    readonly property int pos: posOf()
                    readonly property var blk: root.cur.blocks[pos]
                    x: 0
                    y: pos * 38
                    width: partsBox.width
                    height: 30
                    spacing: 8
                    Behavior on y { enabled: partsBox.ready; NumberAnimation { duration: root.pal.dSlow; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: NL.names[br.modelData]
                        color: br.blk.on ? root.pal.text : root.pal.muted
                        font.family: root.pal.uiFont
                        font.pixelSize: root.pal.tBody
                        font.weight: Font.Medium
                    }
                    Chip { pal: root.pal; implicitHeight: 28; label: br.blk.on ? "Shown" : "Hidden"; on: br.blk.on; onClicked: root.edited(NL.toggleBlock(root.cur, br.modelData)) }
                    Chip { pal: root.pal; implicitHeight: 28; label: "\u25B2"; opacity: br.pos > 0 ? 1 : 0.35; onClicked: if (br.pos > 0) root.edited(NL.moveBlock(root.cur, br.modelData, -1)) }
                    Chip { pal: root.pal; implicitHeight: 28; label: "\u25BC"; opacity: br.pos < root.cur.blocks.length - 1 ? 1 : 0.35; onClicked: if (br.pos < root.cur.blocks.length - 1) root.edited(NL.moveBlock(root.cur, br.modelData, 1)) }
                }
            }
        }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            visible: root.sec === "parts" && root.skyEmpty && root.cur.blocks.some(function (b) { return b.id === "sky" && b.on })
            Layout.fillWidth: true
            text: "The constellation band has nothing to draw, so it takes no space."
            color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap; wrapMode: Text.WordWrap
        }

        // ---- stars
        ColumnLayout {
            visible: root.sec === "stars"
            Layout.fillWidth: true
            spacing: 8
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                visible: !root.stars
                Layout.fillWidth: true
                text: "Constellations are off (Settings > Constellations)."
                color: root.pal.warn; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap; wrapMode: Text.WordWrap
            }
            Flow {
                Layout.fillWidth: true
                spacing: 8
                Chip { pal: root.pal; implicitHeight: 30; label: "Behind the whole box"; on: root.cur.behind; onClicked: root.edited(NL.edit(root.cur, "behind", !root.cur.behind)) }
                Chip { pal: root.pal; implicitHeight: 30; label: "Stars in popups"; on: root.cur.toastStars; onClicked: root.edited(NL.edit(root.cur, "toastStars", !root.cur.toastStars)) }
            }
            NbSlider { Layout.fillWidth: true; pal: root.pal; label: "Band height"; from: 0; to: 260; value: root.cur.skyH; zeroText: "Auto"; onPicked: v => root.edited(NL.edit(root.cur, "skyH", v)) }
            NbSlider { Layout.fillWidth: true; pal: root.pal; label: "Drifting dots"; from: 0; to: 24; value: root.cur.dots; unit: ""; zeroText: "None"; onPicked: v => root.edited(NL.edit(root.cur, "dots", v)) }
            NbSlider { Layout.fillWidth: true; pal: root.pal; label: "Flying stars"; from: 0; to: 20; value: root.cur.fly; unit: ""; zeroText: "None"; onPicked: v => root.edited(NL.edit(root.cur, "fly", v)) }
        }

        // ---- spacing and shape
        ColumnLayout {
            visible: root.sec === "spacing"
            Layout.fillWidth: true
            spacing: 8
            NbSlider { Layout.fillWidth: true; pal: root.pal; label: "Padding"; from: 8; to: 36; value: root.cur.pad; onPicked: v => root.edited(NL.edit(root.cur, "pad", v)) }
            NbSlider { Layout.fillWidth: true; pal: root.pal; label: "Between parts"; from: 4; to: 28; value: root.cur.gap; onPicked: v => root.edited(NL.edit(root.cur, "gap", v)) }
            NbSlider { Layout.fillWidth: true; pal: root.pal; label: "Between notifications"; from: 2; to: 24; value: root.cur.rowGap; onPicked: v => root.edited(NL.edit(root.cur, "rowGap", v)) }
            NbSlider { Layout.fillWidth: true; pal: root.pal; label: "Corner roundness"; from: 8; to: 40; value: root.cur.radius; onPicked: v => root.edited(NL.edit(root.cur, "radius", v)) }
            NbSlider { Layout.fillWidth: true; pal: root.pal; label: "Width"; from: 320; to: 560; value: root.cur.width; onPicked: v => root.edited(NL.edit(root.cur, "width", v)) }
        }

    }
    property bool movingStars: true
}
