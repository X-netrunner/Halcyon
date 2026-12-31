import QtQuick
import "LoginLayouts.js" as LL

// GLANCE: the lock / login layout with Lucid's structure and Halcyon's colours and fonts.
//   resting   a big two-tone clock (two lines or one), the date, status chips top right, the song that is playing, and one quiet "Type to unlock" pill
//   typing    the first key (or a click) brings the sign-in forward: the pill springs open into the password box, the rest steps back and dims,
//             and after `rest` seconds of quiet the day comes back
//   enter     every piece rises into place one after another on a damped spring (one timeline, `tl`, drives them all)
// Options: host.glance (LoginLayouts.js glance()): style centre | split | minimal, chips | icons, power bar | round | off, clock stacked | inline, media, notes, rest, message.
// Shared by the lock screen, the login manager and the Login builder's preview (host = a LoginState): it reads only `host.*` and knows nothing else.
Item {
    id: lay
    property var host
    readonly property var pal: host.pal
    readonly property var g: host.glance
    readonly property real m: Math.round(width * 0.04)
    readonly property bool split: g.style === "split"
    readonly property bool mini: g.style === "minimal"
    function focusInput() { field.focusInput() }
    function cp(n) { return String.fromCodePoint(n) }
    function lerp(a, b, t) { return a + (b - a) * t }

    // ---------------------------------------------------------------- resting <-> typing
    property bool engaged: false
    readonly property bool busyTyping: host.buffer.length > 0 || host.busy || host.statusKind === "bad" || host.menu !== "" || host.powerAsk !== ""
    onBusyTypingChanged: { if (busyTyping) wake(); else restT.restart() }
    function wake() { engaged = true; restT.restart() }
    Timer { id: restT; interval: Math.round(lay.g.rest * 1000); onTriggered: { if (!lay.busyTyping) lay.engaged = false } }
    Connections { target: lay.host; function onKickTickChanged() { lay.wake() } }
    // e: fades and colours (never past 1). es: sizes and places (a spring, slips a little past 1 and settles)
    property real e: engaged ? 1 : 0
    Behavior on e { NumberAnimation { duration: LL.ms(lay.pal, 320); easing.type: Easing.BezierSpline; easing.bezierCurve: LL.fx } }
    property real es: engaged ? 1 : 0
    Behavior on es { NumberAnimation { duration: LL.ms(lay.pal, 480); easing.type: Easing.BezierSpline; easing.bezierCurve: LL.spring } }
    // what steps back while you type (minimal: what is not there until you type)
    readonly property real back: mini ? Math.min(1, e) : 1 - 0.6 * Math.min(1, e)

    // ---------------------------------------------------------------- the entrance: one timeline, a spring per piece, 0.14 of a step apart
    property real tl: 0
    readonly property real unit: LL.ms(pal, 480)
    readonly property real stepMs: unit * 0.14
    readonly property bool go: host.appear > 0.02
    function ep(i) { return LL.springOut((tl - i * stepMs) / Math.max(1, unit)) }
    function fade(i) { return Math.max(0, Math.min(1, ep(i) * 1.6)) }
    function rise(i) { return (1 - ep(i)) * 28 }
    onGoChanged: if (go) enterAnim.restart()
    Component.onCompleted: if (go) enterAnim.restart()
    NumberAnimation { id: enterAnim; target: lay; property: "tl"; from: 0; to: lay.unit + lay.stepMs * 8 + 1; duration: lay.unit + lay.stepMs * 8 + 1; easing.type: Easing.Linear }

    // ---------------------------------------------------------------- facts
    readonly property string greeting: { var h = host.now.getHours(); return h < 5 ? "Still up?" : (h < 12 ? "Good morning" : (h < 18 ? "Good afternoon" : (h < 22 ? "Good evening" : "Good night"))) }
    readonly property var tparts: host.timeText.split(":")
    readonly property string hh: tparts[0]
    readonly property string mm: tparts.length > 1 ? tparts[1] : ""

    // a click anywhere brings the sign-in forward
    MouseArea {
        anchors.fill: parent; z: -2
        enabled: lay.host.interactive
        onClicked: { lay.wake(); lay.focusInput() }
    }
    // the screen goes a little darker behind the sign-in while you type
    Rectangle { anchors.fill: parent; z: -3; color: lay.pal.bg; opacity: 0.38 * Math.min(1, lay.e) }

    // ---------------------------------------------------------------- chips (top right)
    Row {
        id: chips
        spacing: 8
        anchors.right: parent.right; anchors.rightMargin: lay.m
        y: Math.round(lay.m * 0.7)
        opacity: lay.fade(0) * lay.back
        transform: Translate { y: -lay.rise(0) }
        move: Transition { NumberAnimation { properties: "x"; duration: LL.ms(lay.pal, 380); easing.type: Easing.BezierSpline; easing.bezierCurve: LL.spring } }
        LoginChip { pal: lay.pal; visible: lay.host.pWifi; glyph: lay.cp(0xF05A9); label: lay.host.wifiName; iconOnly: lay.g.chips === "icons" }
        LoginChip { pal: lay.pal; visible: lay.host.btText !== ""; glyph: lay.cp(0xF00AF); label: lay.host.btText; iconOnly: lay.g.chips === "icons" }
        LoginChip {
            pal: lay.pal; visible: lay.host.pBattery
            glyph: lay.cp(lay.host.batCharging ? 0xF0084 : 0xF0079); label: lay.host.batText
            tone: lay.host.batLow ? "bad" : (lay.host.batCharging ? "accent" : "muted")
            iconOnly: lay.g.chips === "icons" && !lay.host.batLow
        }
        LoginChip { pal: lay.pal; visible: lay.g.notes && lay.host.notifCount > 0; glyph: lay.cp(0xF009C); label: String(lay.host.notifCount); tone: "accent"; iconOnly: lay.g.chips === "icons" }
        LoginChip { pal: lay.pal; visible: lay.host.pKeyboard; glyph: lay.cp(0xF030C); label: lay.host.kbText; iconOnly: lay.g.chips === "icons" }
        LoginChip {
            pal: lay.pal; visible: lay.host.pSession
            glyph: lay.cp(0xF0379); label: lay.host.sessionName; tone: "accent"; iconOnly: lay.g.chips === "icons"
            clickable: lay.host.interactive && (lay.host.canSwitchMenu || lay.host.sessionCount > 1)
            onClicked: lay.host.menuToggle("session")
        }
    }

    // ---------------------------------------------------------------- the day: date and clock
    Item {
        id: day
        readonly property bool stacked: lay.g.clock === "stacked"
        readonly property real px: Math.round((stacked ? Math.min(lay.width * 0.12, lay.height * 0.19) : Math.min(lay.width * 0.17, lay.height * 0.24)) * lay.host.clockScale)
        width: Math.max(dateRow.width, clk.width)
        height: clk.y + clk.height
        visible: lay.host.pClock || lay.host.pDate
        readonly property real cardSpace: media.visible ? media.height + 26 : 0
        x: lay.split ? lay.m * 1.5 : (lay.width - width) / 2
        y: lay.split ? (lay.height - height - cardSpace) / 2
           : (lay.mini ? lay.lerp((lay.height - height) / 2, lay.height * 0.10, lay.es) : lay.height * 0.08)
        opacity: lay.fade(1) * (1 - 0.35 * Math.min(1, lay.e))
        transform: Translate { y: lay.rise(1) }

        Row {
            id: dateRow
            visible: lay.host.pDate
            spacing: 12
            x: lay.split ? 0 : (day.width - width) / 2
            Text {
                renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                text: lay.greeting; color: lay.pal.accent
                font.family: lay.pal.mono; font.pixelSize: lay.pal.tCap + 2; font.capitalization: Font.AllUppercase; font.letterSpacing: 3
            }
            Text {
                renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                text: lay.host.dateText; color: lay.pal.muted
                font.family: lay.pal.mono; font.pixelSize: lay.pal.tCap + 2; font.capitalization: Font.AllUppercase; font.letterSpacing: 3
            }
        }
        Item {
            id: clk
            visible: lay.host.pClock
            y: dateRow.visible ? dateRow.height + 10 : 0
            x: lay.split ? 0 : (day.width - width) / 2
            width: day.stacked ? Math.max(hh1.implicitWidth, mm1.implicitWidth) + (ap.visible ? ap.implicitWidth + 10 : 0) : inl.width + (ap.visible ? ap.implicitWidth + 10 : 0)
            height: day.stacked ? hh1.implicitHeight * 0.84 + mm1.implicitHeight * 0.84 : inl.height
            // two lines: the hour over the minute, the minute in the accent
            Text {
                id: hh1; visible: day.stacked
                renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                font.features: ({ "zero": 1 }); text: lay.hh; color: lay.pal.text
                font.family: lay.pal.uiFont; font.pixelSize: day.px; font.weight: day.px < 20 ? Font.Normal : Font.Light
                y: -day.px * 0.08
            }
            Text {
                id: mm1; visible: day.stacked
                renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                text: lay.mm; color: lay.pal.accent
                font.family: lay.pal.uiFont; font.pixelSize: day.px; font.weight: Font.DemiBold
                y: hh1.implicitHeight * 0.84 - day.px * 0.08
            }
            // one line
            Row {
                id: inl; visible: !day.stacked
                Text {
                    renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                    font.features: ({ "zero": 1 }); text: lay.hh + ":"; color: lay.pal.text
                    font.family: lay.pal.uiFont; font.pixelSize: day.px; font.weight: day.px < 20 ? Font.Normal : Font.Light
                }
                Text {
                    renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                    text: lay.mm; color: lay.pal.accent
                    font.family: lay.pal.uiFont; font.pixelSize: day.px; font.weight: Font.DemiBold
                }
            }
            Text {
                id: ap
                visible: lay.host.ampm !== ""
                renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                x: (day.stacked ? Math.max(hh1.implicitWidth, mm1.implicitWidth) : inl.width) + 10
                y: day.stacked ? 6 : inl.height * 0.18
                text: lay.host.ampm.toLowerCase(); color: lay.pal.muted
                font.family: lay.pal.uiFont; font.pixelSize: Math.round(day.px * 0.2)
            }
        }
    }

    component MediaBtn: Item {
        id: mb
        property var pal
        property var host
        property string glyph: ""
        signal activated()
        width: 36; height: 46
        scale: mma.pressed ? 0.88 : (mma.containsMouse ? 1.1 : 1)
        Behavior on scale { NumberAnimation { duration: LL.ms(mb.pal, 260); easing.type: Easing.BezierSpline; easing.bezierCurve: LL.spring } }
        Text {
            anchors.centerIn: parent
            renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
            text: mb.glyph; color: mma.containsMouse ? mb.pal.text : mb.pal.muted
            font.family: mb.pal.mono; font.pixelSize: 20
            Behavior on color { ColorAnimation { duration: LL.ms(mb.pal, 160) } }
        }
        MouseArea { id: mma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: mb.host.interactive; onClicked: mb.activated() }
    }

    component RoundBtn: Rectangle {
        id: rb
        property var pal
        property var host
        property string word: ""
        property string glyph: ""
        readonly property bool armed: host.powerAsk === word
        width: 44; height: 44; radius: 22
        color: armed ? Qt.alpha(pal.bad, 0.2) : Qt.alpha(pal.surface, 0.92)
        border.width: 1; border.color: armed ? pal.bad : pal.line
        scale: rma.pressed ? 0.9 : (rma.containsMouse ? 1.08 : 1)
        Behavior on scale { NumberAnimation { duration: LL.ms(rb.pal, 260); easing.type: Easing.BezierSpline; easing.bezierCurve: LL.spring } }
        Behavior on color { ColorAnimation { duration: LL.ms(rb.pal, 180) } }
        Text {
            anchors.centerIn: parent
            renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
            text: rb.glyph; color: rb.armed ? rb.pal.bad : (rma.containsMouse ? rb.pal.text : rb.pal.muted)
            font.family: rb.pal.mono; font.pixelSize: 20
        }
        Text {
            renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
            anchors.horizontalCenter: parent.horizontalCenter; y: -24
            text: rb.armed ? rb.word + "? Click again" : rb.word
            color: rb.armed ? rb.pal.bad : rb.pal.text
            font.family: rb.pal.uiFont; font.pixelSize: rb.pal.tCap + 1
            opacity: rb.armed || rma.containsMouse ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: LL.ms(rb.pal, 160) } }
        }
        HoldArea { id: rma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: rb.host.interactive; hold: rb.word !== "Sleep"; barColor: rb.host.pal.bad; onTapped: rb.host.powerPress(rb.word); onConfirmed: rb.host.powerHeld(rb.word) }
    }

    // ---------------------------------------------------------------- the song that is playing
    Rectangle {
        id: media
        visible: lay.host.hasMedia && lay.g.media
        width: Math.round(Math.min(380, Math.max(300, lay.width * 0.26))); height: 76
        radius: 24
        color: Qt.alpha(lay.pal.surface, 0.92)
        border.width: 1; border.color: lay.pal.line
        x: lay.split ? lay.m * 1.5 : (lay.width - width) / 2
        y: day.y + day.height + 26
        opacity: lay.fade(2) * lay.back
        transform: Translate { y: lay.rise(2) }

        LoginAvatar {
            host: lay.host; src: lay.host.mediaArt; initial: "\u266A"; size: 60; keyRings: false
            x: 8; anchors.verticalCenter: parent.verticalCenter
        }
        Column {
            x: 78; anchors.verticalCenter: parent.verticalCenter
            width: ctl.x - 78 - 6
            spacing: 2
            Text {
                renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                width: parent.width; elide: Text.ElideRight
                text: lay.host.mediaTitle; color: lay.pal.text
                font.family: lay.pal.uiFont; font.pixelSize: lay.pal.tBody + 1; font.weight: Font.DemiBold
            }
            Text {
                renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                width: parent.width; elide: Text.ElideRight
                text: lay.host.mediaArtist; color: lay.pal.muted
                font.family: lay.pal.uiFont; font.pixelSize: lay.pal.tCap + 1
            }
        }
        Row {
            id: ctl
            anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            MediaBtn { pal: lay.pal; host: lay.host; glyph: lay.cp(0xF04AE); onActivated: lay.host.mediaAct("prev") }
            Item {
                width: 46; height: 46
                scale: pma.pressed ? 0.9 : (pma.containsMouse ? 1.07 : 1)
                Behavior on scale { NumberAnimation { duration: LL.ms(lay.pal, 260); easing.type: Easing.BezierSpline; easing.bezierCurve: LL.spring } }
                // the song's progress runs round the play button
                Canvas {
                    id: ring
                    anchors.fill: parent
                    onPaint: {
                        var ctx = getContext("2d"); ctx.reset()
                        ctx.lineWidth = 2.5; ctx.lineCap = "round"
                        ctx.strokeStyle = lay.pal.wash3.toString()
                        ctx.beginPath(); ctx.arc(23, 23, 20, 0, 2 * Math.PI); ctx.stroke()
                        var p = Math.max(0, Math.min(1, lay.host.mediaProgress))
                        if (p > 0.002) {
                            ctx.strokeStyle = lay.pal.accent.toString()
                            ctx.beginPath(); ctx.arc(23, 23, 20, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * p); ctx.stroke()
                        }
                    }
                    Connections { target: lay.host; function onMediaProgressChanged() { ring.requestPaint() } }
                    Connections { target: lay.pal; function onAccentChanged() { ring.requestPaint() } }
                    Component.onCompleted: requestPaint()
                }
                GlyphFade {
                    anchors.centerIn: parent
                    renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                    glyph: lay.cp(lay.host.mediaPlaying ? 0xF03E4 : 0xF040A); color: lay.pal.accent
                    font.family: lay.pal.mono; font.pixelSize: 22
                }
                MouseArea { id: pma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: lay.host.interactive; onClicked: lay.host.mediaAct("toggle") }
            }
            MediaBtn { pal: lay.pal; host: lay.host; glyph: lay.cp(0xF04AD); onActivated: lay.host.mediaAct("next") }
        }
    }

    // ---------------------------------------------------------------- the sign-in: a quiet pill that springs open into the password box
    Item {
        id: signin
        readonly property real avW: 52
        readonly property real restW: 200
        readonly property real formW: Math.max(260, Math.min(Math.max(320, lay.width * 0.26), 460) - avW - 12)
        readonly property real fw: restW + (formW - restW) * lay.es
        width: avW + 12 + fw
        height: 56
        x: lay.split ? lay.width - width - lay.m * 1.5 : (lay.width - width) / 2
        y: lay.split ? (lay.height - height) / 2 : Math.max(lay.height * 0.70, media.visible ? media.y + media.height + 56 : 0)
        opacity: lay.fade(3) * (lay.mini ? Math.min(1, lay.e) : 1)
        transform: Translate { y: lay.rise(3) }

        // the name, small, above the picture
        Text {
            id: nameTxt
            renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
            y: -26; x: 0
            text: lay.host.userLabel + (lay.host.canSwitchMenu ? "  \u25BE" : "")
            color: nma.containsMouse ? lay.pal.text : lay.pal.accent
            scale: nma.pressed && nma.enabled ? 0.97 : 1
            Behavior on color { ColorAnimation { duration: lay.pal.dFast } }
            Behavior on scale { NumberAnimation { duration: lay.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
            font.family: lay.pal.mono; font.pixelSize: lay.pal.tCap + 1; font.capitalization: Font.AllUppercase; font.letterSpacing: 2.5
            MouseArea { id: nma; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: lay.host.interactive && lay.host.canSwitchMenu; onClicked: lay.host.menuToggle("user") }
        }
        LoginAvatar {
            host: lay.host; src: lay.host.avatar; initial: (lay.host.userLabel || "?").charAt(0).toUpperCase(); size: signin.avW; keyRings: false
            anchors.verticalCenter: parent.verticalCenter
        }
        // "Type to unlock" asks to be used: every few seconds a ring leaves the pill and the pill hops, until you start typing
        Rectangle {
            id: ask
            x: signin.avW + 12; width: signin.fw; height: parent.height; radius: height / 2
            color: "transparent"; border.width: 1.5; border.color: lay.pal.accent
            opacity: 0; scale: 1
            SequentialAnimation {
                loops: Animation.Infinite
                running: lay.visible && !lay.engaged && lay.pal.motion > 0.05 && lay.host.interactive && lay.go
                PauseAnimation { duration: 4200 }
                ParallelAnimation {
                    NumberAnimation { target: ask; property: "opacity"; from: 0.55; to: 0; duration: 900; easing.type: Easing.OutCubic }
                    NumberAnimation { target: ask; property: "scale"; from: 1; to: 1.12; duration: 900; easing.type: Easing.OutCubic }
                }
            }
        }
        LoginField {
            id: field
            host: lay.host; variant: "pill"
            placeholder: lay.engaged ? "Password" : ""
            x: signin.avW + 12; width: signin.fw; height: parent.height
            family: lay.pal.uiFont; fontSize: lay.pal.tBody
        }
        Text {
            renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
            x: field.x; width: field.width; height: field.height
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            text: "Type to unlock"; color: lay.pal.muted
            font.family: lay.pal.uiFont; font.pixelSize: lay.pal.tBody
            opacity: Math.max(0, 1 - lay.e * 1.8)
        }
        // what is going on, under the box
        Text {
            renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
            x: field.x; y: field.height + 10; width: field.width
            elide: Text.ElideRight; horizontalAlignment: Text.AlignLeft
            text: lay.host.line; color: lay.host.lineColor
            font.family: lay.pal.uiFont; font.pixelSize: lay.pal.tCap + 1
            opacity: lay.host.statusKind === "bad" ? 1 : Math.min(1, lay.e)
            Behavior on opacity { NumberAnimation { duration: LL.ms(lay.pal, 200) } }
        }
    }
    LoginMenu { host: lay.host; kind: "user"; x: signin.x; y: signin.y - height - 34 }
    LoginMenu { host: lay.host; kind: "session"; anchors.right: chips.right; anchors.top: chips.bottom; anchors.topMargin: 10 }

    // ---------------------------------------------------------------- your own line
    Text {
        visible: text !== ""
        renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
        text: lay.g.message
        color: lay.pal.muted
        font.family: lay.pal.uiFont; font.pixelSize: lay.pal.tBody; font.italic: true
        x: lay.split ? lay.m * 1.5 : (lay.width - width) / 2
        y: lay.height - lay.m * 1.6
        opacity: lay.fade(5) * lay.back
        transform: Translate { y: lay.rise(5) }
    }

    // ---------------------------------------------------------------- power: a bar, or round buttons (Sleep / Restart / Shut down ask twice, as ever)
    Rectangle {
        id: pbar
        visible: lay.host.pPower && lay.g.power === "bar"
        height: 40; radius: 20
        width: pw.width + 40
        color: Qt.alpha(lay.pal.surface, 0.92); border.width: 1; border.color: lay.pal.line
        x: lay.width - width - lay.m; y: lay.height - height - Math.round(lay.m * 0.8)
        opacity: lay.fade(4) * lay.back
        transform: Translate { y: lay.rise(4) }
        LoginWords { id: pw; host: lay.host; anchors.centerIn: parent; pixelSize: lay.pal.tCap + 2; family: lay.pal.uiFont; spacing: 20 }
    }
    Row {
        id: pround
        visible: lay.host.pPower && lay.g.power === "round"
        spacing: 10
        x: lay.width - width - lay.m; y: lay.height - height - Math.round(lay.m * 0.8)
        opacity: lay.fade(4) * lay.back
        transform: Translate { y: lay.rise(4) }
        RoundBtn { pal: lay.pal; host: lay.host; word: "Sleep"; glyph: lay.cp(0xF04B2) }
        RoundBtn { pal: lay.pal; host: lay.host; word: "Restart"; glyph: lay.cp(0xF0709) }
        RoundBtn { pal: lay.pal; host: lay.host; word: "Shut down"; glyph: lay.cp(0xF0425) }
    }

}
