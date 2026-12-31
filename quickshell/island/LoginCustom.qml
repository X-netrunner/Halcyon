import QtQuick

// "YOUR OWN": a screen made of pieces you place yourself. host.items is the list (LoginLayouts.js cleanItems: kind, x, y, scale, colour, font ...);
// each piece is drawn where its centre (x, y as a share of the screen) says. The password box is always one of them. Shared by the lock screen,
// the login manager and the Login builder (host = a LoginState). In the builder (host.editing) the pieces can be picked, dragged and resized:
// nothing is written while a piece is dragged, the builder gets one itemMove / itemResize when it is let go.
//
// A piece is only DATA that picks how something the host already has is drawn (the clock, the name, the picture, the password box, the power
// words ...). A piece never runs anything: the power words go to host.powerPress() like in every other layout, and the host maps them to its
// own fixed commands.
Item {
    id: lay
    property var host
    readonly property var pal: host.pal
    readonly property real u: Math.max(0.4, height / 1080)       // every size follows the screen height, so a design looks the same on any screen
    readonly property bool edit: host.editing === true
    readonly property real ed: 1 / Math.max(0.12, host.viewScale)           // editing chrome (outlines, grips, snap lines) is drawn this much bigger in a shrunken preview
    property var fieldItem: null                                  // the password box (set by the password piece)
    property real guideX: -1                                      // the snap lines shown while a piece is dragged (a share of the screen, -1 = none)
    property real guideY: -1
    function focusInput() { if (fieldItem) fieldItem.focusInput() }

    function has(kind) {
        var l = host.items || []
        for (var i = 0; i < l.length; i++) if (l[i].kind === kind) return true
        return false
    }
    function fam(k) { return k === "serif" ? pal.serifFont : (k === "mono" ? pal.mono : pal.uiFont) }
    function col(k) { return k === "accent" ? pal.accent : (k === "accent2" ? (pal.accent2 !== undefined ? pal.accent2 : pal.accent) : (k === "muted" ? pal.muted : pal.text)) }
    readonly property var baseSize: ({ clock: 120, date: 18, greeting: 30, name: 24, status: 14, session: 13, keyboard: 13, wifi: 13, battery: 13, power: 14, label: 26 })
    readonly property string greetText: { var h = host.now.getHours(); return h < 5 ? "Good night" : (h < 12 ? "Good morning" : (h < 18 ? "Good afternoon" : "Good evening")) }

    // keep a dragged piece on the screen and pull it to the centre lines and to the other pieces' lines (hold Alt to move freely)
    function snapTo(id, fx, fy, fw, fh, on) {
        var hx = fw / 2, hy = fh / 2
        fx = Math.max(Math.max(0.02, hx), Math.min(Math.min(0.98, 1 - hx), fx))
        fy = Math.max(Math.max(0.02, hy), Math.min(Math.min(0.98, 1 - hy), fy))
        var gx = -1, gy = -1
        if (on) {
            var tx = [0.5], ty = [0.5], l = host.items || []
            for (var i = 0; i < l.length; i++) if (l[i].id !== id) { tx.push(l[i].x); ty.push(l[i].y) }
            var bx = 8 / Math.max(1, width), by = 8 / Math.max(1, height), dx = bx, dy = by
            for (var a = 0; a < tx.length; a++) if (Math.abs(tx[a] - fx) < dx) { dx = Math.abs(tx[a] - fx); gx = tx[a] }
            for (var b = 0; b < ty.length; b++) if (Math.abs(ty[b] - fy) < dy) { dy = Math.abs(ty[b] - fy); gy = ty[b] }
            if (gx >= 0) fx = gx
            if (gy >= 0) fy = gy
        }
        lay.guideX = gx; lay.guideY = gy
        return { x: fx, y: fy }
    }

    // the empty screen: a press lets go of the picked piece
    MouseArea { anchors.fill: parent; enabled: lay.edit; z: -1; onPressed: lay.host.itemPick("") }

    Repeater {
        model: lay.host.items
        delegate: Item {
            id: it
            required property var modelData
            readonly property var d: modelData
            readonly property string kind: d.kind
            property real fx: d.x                      // the live place and size (a drag changes only these; the list is written when it is let go)
            property real fy: d.y
            property real sc: d.scale
            property real ww: d.w === undefined ? 0 : d.w
            readonly property var spec: { var o = {}; for (var k in d) o[k] = d[k]; o.scale = sc; if (d.w !== undefined) o.w = ww; return o }
            readonly property bool picked: lay.edit && lay.host.pick === d.id
            readonly property bool usesW: kind === "password" || kind === "line"
            readonly property bool hostsUser: kind === "name" || (kind === "avatar" && !lay.has("name"))
            readonly property bool hostsSession: kind === "session"
            // a piece whose thing is off or unknown takes no room (the host's switches and facts)
            readonly property bool shown: kind === "clock" ? lay.host.pClock : kind === "date" ? lay.host.pDate : kind === "avatar" ? lay.host.pAvatar
                                        : kind === "session" ? lay.host.pSession : kind === "keyboard" ? lay.host.pKeyboard : kind === "wifi" ? lay.host.pWifi
                                        : kind === "battery" ? lay.host.pBattery : kind === "power" ? lay.host.pPower : true
            visible: shown && width > 0
            opacity: d.opacity
            width: ld.item ? ld.item.width : 0
            height: ld.item ? ld.item.height : 0
            readonly property string al: d.align === "l" || d.align === "r" ? d.align : "c"       // what x means: the piece's left edge, right edge or middle
            x: Math.round(Math.max(4, Math.min(lay.width - width - 4, fx * lay.width - (al === "l" ? 0 : (al === "r" ? width : width / 2)))))
            y: Math.round(Math.max(4, Math.min(lay.height - height - 4, fy * lay.height - height / 2)))
            z: ((hostsUser && lay.host.menu === "user") || (hostsSession && lay.host.menu === "session")) ? 50 : (picked ? 5 : 0)

            // held in the builder: raised a little, over an accent shadow
            transform: Translate { y: em.pressed ? -3 * lay.ed : 0 }
            DragLift { pal: lay.pal; up: lay.edit && em.pressed; radius: 6 * lay.ed; unit: lay.ed }
            Loader {
                id: ld
                sourceComponent: it.kind === "password" ? cPass : (it.kind === "avatar" ? cAvatar : (it.kind === "power" ? cPower : (it.kind === "line" ? cLine : cText)))
                onLoaded: item.spec = Qt.binding(function () { return it.spec })
            }
            // the lists "Log in as" and "Desktop" open next to the piece that asks for them
            Loader {
                active: it.hostsUser
                sourceComponent: Component {
                    LoginMenu {
                        host: lay.host; kind: "user"
                        x: Math.max(-it.x + 8, Math.min(lay.width - it.x - width - 8, (it.width - width) / 2))
                        y: it.y > lay.height * 0.55 ? -height - 8 : it.height + 8
                    }
                }
            }
            Loader {
                active: it.hostsSession
                sourceComponent: Component {
                    LoginMenu {
                        host: lay.host; kind: "session"
                        x: Math.max(-it.x + 8, Math.min(lay.width - it.x - width - 8, (it.width - width) / 2))
                        y: it.y > lay.height * 0.55 ? -height - 8 : it.height + 8
                    }
                }
            }

            // ---- editing: an outline, the whole piece is the handle, and a round grip to make it bigger or smaller
            DragLift { pal: lay.pal; up: em.pressed && em.moved; radius: 6 * lay.ed; unit: lay.ed }
            Rectangle {
                visible: lay.edit
                anchors.fill: parent; anchors.margins: -6 * lay.ed
                radius: 6 * lay.ed
                color: it.picked ? Qt.alpha(lay.pal.accent, 0.08) : "transparent"
                border.width: (it.picked ? 2 : 1) * lay.ed
                border.color: it.picked ? lay.pal.accent : Qt.alpha(lay.pal.accent, em.containsMouse ? 0.7 : 0.28)
            }
            MouseArea {
                id: em
                visible: lay.edit; enabled: lay.edit
                anchors.fill: parent; anchors.margins: -10 * lay.ed
                hoverEnabled: true
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                z: 20
                property real gx: 0
                property real gy: 0
                property bool moved: false
                function drop() {
                    lay.guideX = -1; lay.guideY = -1
                    if (moved) lay.host.itemMove(it.d.id, it.fx, it.fy)
                    moved = false
                }
                onPressed: function (m) {
                    var p = em.mapToItem(lay, m.x, m.y)
                    gx = p.x - (it.x + it.width / 2); gy = p.y - (it.y + it.height / 2); moved = false
                    lay.host.itemPick(it.d.id)
                }
                onPositionChanged: function (m) {
                    if (!pressed) return
                    var p = em.mapToItem(lay, m.x, m.y)
                    var r = lay.snapTo(it.d.id, (p.x - gx) / lay.width, (p.y - gy) / lay.height, it.width / lay.width, it.height / lay.height, (m.modifiers & Qt.AltModifier) === 0)
                    moved = true
                    it.fx = it.al === "l" ? r.x - it.width / lay.width / 2 : (it.al === "r" ? r.x + it.width / lay.width / 2 : r.x)      // stored as the left / right edge for an aligned piece
                    it.fy = r.y
                }
                onReleased: drop()
                onCanceled: drop()
            }
            Rectangle {
                id: grip
                visible: it.picked
                width: 14 * lay.ed; height: width; radius: width / 2
                x: it.usesW ? parent.width + 6 * lay.ed : parent.width + 4 * lay.ed
                y: it.usesW ? (parent.height - height) / 2 : parent.height + 4 * lay.ed
                color: lay.pal.accent
                border.width: 2 * lay.ed; border.color: lay.pal.bg
                z: 30
                MouseArea {
                    id: gm
                    anchors.fill: parent; anchors.margins: -8 * lay.ed
                    cursorShape: it.usesW ? Qt.SizeHorCursor : Qt.SizeFDiagCursor
                    property real d0: 1
                    property real v0: 1
                    onPressed: function (m) {
                        var p = gm.mapToItem(lay, m.x, m.y)
                        d0 = Math.max(8, Math.sqrt(Math.pow(p.x - (it.x + it.width / 2), 2) + Math.pow(p.y - (it.y + it.height / 2), 2))); v0 = it.sc
                    }
                    onPositionChanged: function (m) {
                        if (!pressed) return
                        var p = gm.mapToItem(lay, m.x, m.y), cx = it.x + it.width / 2, cy = it.y + it.height / 2
                        if (it.usesW) it.ww = Math.max(it.kind === "line" ? 0.02 : 0.1, Math.min(0.7, 2 * Math.abs(p.x - cx) / lay.width))
                        else it.sc = Math.max(0.4, Math.min(3, v0 * Math.sqrt(Math.pow(p.x - cx, 2) + Math.pow(p.y - cy, 2)) / d0))
                    }
                    onReleased: lay.host.itemResize(it.d.id, it.usesW ? "w" : "scale", it.usesW ? it.ww : it.sc)
                }
            }
        }
    }

    // the snap lines while dragging
    Rectangle { visible: lay.edit && lay.guideX >= 0; x: Math.round(lay.guideX * lay.width); width: lay.ed; height: lay.height; color: lay.pal.accent; opacity: 0.6; z: 60 }
    Rectangle { visible: lay.edit && lay.guideY >= 0; y: Math.round(lay.guideY * lay.height); height: lay.ed; width: lay.width; color: lay.pal.accent; opacity: 0.6; z: 60 }

    // ---------------------------------------------------------------- what each kind of piece draws (every one gets its `spec` from the list)
    // the words: clock, date, greeting, name, status, session, keyboard, Wi-Fi, battery and your own text
    Component {
        id: cText
        Item {
            id: tc
            property var spec: ({ kind: "label", scale: 1, font: "sans", color: "text" })
            readonly property string k: spec.kind
            readonly property real px: Math.max(6, Math.round((lay.baseSize[k] || 16) * spec.scale * lay.u))
            readonly property bool clickable: lay.host.interactive && ((k === "name" && lay.host.canSwitchMenu) || (k === "session" && lay.host.sessionCount > 1))
            width: main.width + (apm.visible ? apm.width + Math.round(8 * lay.u) : 0)
            height: main.height
            Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; 
                id: main
                textFormat: Text.PlainText
                font.features: ({ "zero": 1 }); text: tc.k === "clock" ? lay.host.timeText
                    : tc.k === "date" ? lay.host.dateText
                    : tc.k === "greeting" ? lay.greetText
                    : tc.k === "name" ? lay.host.userLabel + (lay.host.canSwitchMenu ? "  ▾" : "")
                    : tc.k === "status" ? lay.host.line
                    : tc.k === "session" ? lay.host.sessionName + (lay.host.sessionCount > 1 ? "  ▾" : "")
                    : tc.k === "keyboard" ? lay.host.kbText
                    : tc.k === "wifi" ? lay.host.wifiName
                    : tc.k === "battery" ? lay.host.batText
                    : (tc.spec.text || (lay.edit ? "Your text" : ""))
                color: tc.k === "status" ? lay.host.lineColor
                     : (tc.k === "battery" && lay.host.batLow) ? lay.pal.bad
                     : (tma.containsMouse && tc.clickable) ? lay.pal.text : lay.col(tc.spec.color)
                font.family: lay.fam(tc.spec.font)
                font.pixelSize: tc.px
                font.italic: tc.spec.italic === true
                font.weight: tc.spec.bold === true ? Font.DemiBold : (tc.k === "clock" && tc.spec.font === "sans" && font.pixelSize >= 20 ? Font.Light : Font.Normal)
                font.capitalization: tc.spec.caps === true ? Font.AllUppercase : Font.MixedCase
                font.letterSpacing: tc.spec.caps === true ? Math.max(0.5, tc.px * 0.1) : (tc.k === "clock" ? 1 : 0)
                lineHeight: tc.k === "clock" ? 0.9 : 1
                elide: Text.ElideRight
                width: Math.min(implicitWidth, lay.width * 0.8)
                opacity: tc.k === "name" ? 1 - 0.8 * lay.host.spin : 1
                scale: tma.pressed && tc.clickable ? 0.97 : 1
                Behavior on scale { NumberAnimation { duration: lay.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                transform: Translate { x: tc.k === "name" ? lay.host.spinDir * 30 * lay.host.spin : 0 }
            }
            Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; 
                id: apm
                visible: tc.k === "clock" && lay.host.ampm !== ""
                x: main.width + Math.round(8 * lay.u); y: main.baselineOffset - baselineOffset
                text: lay.host.ampm.toLowerCase()
                color: lay.pal.muted
                font.family: main.font.family; font.italic: main.font.italic; font.pixelSize: Math.round(tc.px * 0.22)
            }
            MouseArea {
                id: tma
                anchors.fill: parent; anchors.margins: -6
                hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                enabled: tc.clickable
                onClicked: lay.host.menuToggle(tc.k === "name" ? "user" : "session")
            }
        }
    }
    Component {
        id: cPass
        Item {
            id: pc
            property var spec: ({ scale: 1, w: 0.26, variant: "pill", font: "mono" })
            width: Math.round(pc.spec.w * lay.width)
            height: Math.round(46 * pc.spec.scale * lay.u)
            LoginField {
                id: f
                anchors.fill: parent
                host: lay.host
                variant: pc.spec.variant === "line" ? "line" : "pill"
                family: lay.fam(pc.spec.font)
                fontSize: Math.max(8, Math.round(14 * pc.spec.scale * lay.u))
                Component.onCompleted: lay.fieldItem = f
                Component.onDestruction: if (lay.fieldItem === f) lay.fieldItem = null
            }
        }
    }
    Component {
        id: cAvatar
        Item {
            id: ac
            property var spec: ({ scale: 1 })
            width: av.width; height: av.height
            scale: avMa.pressed && avMa.enabled ? 0.96 : 1
            Behavior on scale { NumberAnimation { duration: lay.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
            LoginAvatar {
                id: av
                host: lay.host
                src: lay.host.avatar
                initial: (lay.host.userLabel || "?").charAt(0).toUpperCase()
                size: Math.max(24, Math.round(96 * ac.spec.scale * lay.u))
                turn: true
            }
            MouseArea {
                id: avMa
                anchors.fill: parent
                hoverEnabled: true
                enabled: lay.host.interactive && lay.host.canSwitchMenu
                cursorShape: Qt.PointingHandCursor
                onClicked: lay.host.menuToggle("user")
            }
        }
    }
    Component {
        id: cPower
        Item {
            id: wc
            property var spec: ({ scale: 1, dir: "row", font: "sans", color: "muted" })
            width: words.width; height: words.height
            LoginWords {
                id: words
                host: lay.host
                vertical: wc.spec.dir === "column"
                pixelSize: Math.max(6, Math.round(14 * wc.spec.scale * lay.u))
                family: lay.fam(wc.spec.font)
                upper: wc.spec.caps === true
                spacing: Math.round(22 * wc.spec.scale * lay.u)
                hasTone: true
                tone: lay.col(wc.spec.color)
            }
        }
    }
    Component {
        id: cLine
        Rectangle {
            id: lc
            property var spec: ({ scale: 1, w: 0.2, color: "muted" })
            width: Math.round(lc.spec.w * lay.width)
            height: Math.max(1, Math.round(1.5 * lc.spec.scale * lay.u))
            radius: height / 2
            color: lay.col(lc.spec.color)
        }
    }
}
