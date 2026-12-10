import QtQuick
import QtQuick.Shapes

// CONSTELLATION: the people are stars (round pictures) joined by faint dotted lines, set out like a small constellation. The picked star is bigger,
// with a glowing ring, and the password box grows under it. Click a star or use Left / Right to change person. Clock top left in serif with the date
// under it; session, layout, Wi-Fi, battery and Sleep / Restart / Shut down as small mono text bottom right. The sky behind is the host's own
// Backdrop / ModeArt / BarStars, so it matches the rest of Halcyon.
Item {
    id: lay
    property var host
    readonly property var pal: host.pal
    function focusInput() { field.focusInput() }
    readonly property real m: Math.round(width * 0.04)

    // star positions (0..1 inside the sky box) for 1..6 people
    readonly property var spots: [
        [[0.5, 0.5]],
        [[0.3, 0.6], [0.7, 0.4]],
        [[0.15, 0.62], [0.5, 0.28], [0.85, 0.6]],
        [[0.1, 0.62], [0.35, 0.25], [0.64, 0.58], [0.9, 0.22]],
        [[0.06, 0.55], [0.28, 0.2], [0.5, 0.62], [0.74, 0.26], [0.94, 0.6]],
        [[0.04, 0.6], [0.22, 0.22], [0.42, 0.66], [0.6, 0.26], [0.8, 0.64], [0.96, 0.3]]
    ]
    readonly property var shown: {
        var u = host.users || [], n = u.length, first = Math.max(0, Math.min(host.userIdx - 2, n - 6)), cnt = Math.max(1, Math.min(6, n)), out = []
        for (var k = 0; k < cnt; k++) {
            var i = first + k, p = lay.spots[cnt - 1][k]
            out.push({ i: i, label: n ? (u[i].label || u[i].name) : host.userLabel, avatar: n ? (u[i].avatar || "") : host.avatar, fx: p[0], fy: p[1] })
        }
        return out
    }
    readonly property real boxW: Math.min(width * 0.5, 820)
    readonly property real boxH: height * 0.26
    readonly property real boxX: (width - boxW) / 2
    readonly property real boxY: height * 0.26
    readonly property real bigD: host.pAvatar ? 104 : 20
    readonly property real smallD: host.pAvatar ? 58 : 10
    readonly property var pts: shown.map(s => Qt.point(boxX + s.fx * boxW, boxY + s.fy * boxH))
    readonly property int pickK: { for (var k = 0; k < shown.length; k++) if (shown[k].i === host.userIdx) return k; return 0 }

    // the dotted lines between the stars
    Shape {
        anchors.fill: parent
        visible: lay.pts.length > 1
        ShapePath {
            strokeWidth: 1.5
            strokeColor: Qt.alpha(lay.pal.accent, 0.34)
            fillColor: "transparent"
            strokeStyle: ShapePath.DashLine
            dashPattern: [1, 5]
            capStyle: ShapePath.RoundCap
            PathPolyline { path: lay.pts }
        }
    }

    Repeater {
        model: lay.shown
        delegate: Item {
            id: star
            required property var modelData
            required property int index
            readonly property bool sel: modelData.i === host.userIdx
            property real d: sel ? lay.bigD : lay.smallD
            Behavior on d { NumberAnimation { duration: lay.pal.motion > 0.05 ? 240 : 0; easing.type: Easing.OutCubic } }
            x: lay.pts[index].x - width / 2; y: lay.pts[index].y - height / 2
            width: d; height: d
            // with the picture off a star is only a point of light
            Rectangle {
                visible: !host.pAvatar
                anchors.fill: parent; radius: width / 2
                color: star.sel ? lay.pal.accent : lay.pal.muted
                Rectangle { anchors.centerIn: parent; width: parent.width + 14; height: width; radius: width / 2; color: "transparent"; border.width: 1; border.color: Qt.alpha(lay.pal.accent, star.sel ? 0.6 : 0) }
            }
            LoginAvatar {
                visible: host.pAvatar
                anchors.centerIn: parent
                host: lay.host; size: star.d; glow: star.sel; keyRings: star.sel
                src: modelData.avatar; initial: (modelData.label || "?").charAt(0).toUpperCase()
                opacity: star.sel ? 1 : 0.8
            }
            MouseArea { anchors.fill: parent; anchors.margins: -10; cursorShape: Qt.PointingHandCursor; enabled: host.interactive; onClicked: host.userPick(modelData.i) }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.bottom; anchors.topMargin: star.sel ? 18 : 12
                visible: !star.sel || !host.pAvatar || true
                text: modelData.label
                color: star.sel ? lay.pal.accent : lay.pal.muted
                font.family: lay.pal.mono; font.pixelSize: lay.pal.tCap + (star.sel ? 2 : 0)
                font.capitalization: Font.AllUppercase; font.letterSpacing: 2
            }
        }
    }

    // the password box grows under the picked star
    Item {
        id: under
        readonly property real fw: 290
        readonly property real cx: Math.max(fw / 2 + lay.m, Math.min(lay.width - fw / 2 - lay.m, lay.pts[lay.pickK].x))
        x: cx - fw / 2
        y: lay.pts[lay.pickK].y + lay.bigD / 2 + 56
        width: fw; height: 70
        Behavior on x { NumberAnimation { duration: lay.pal.motion > 0.05 ? 260 : 0; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: lay.pal.motion > 0.05 ? 260 : 0; easing.type: Easing.OutCubic } }
        LoginField {
            id: field
            host: lay.host; variant: "pill"
            anchors.horizontalCenter: parent.horizontalCenter
            width: under.fw; height: 44
            NumberAnimation on width { id: grow; running: false; from: 90; to: under.fw; duration: lay.pal.motion > 0.05 ? 320 : 0; easing.type: Easing.OutCubic }
        }
        Connections { target: host; function onUserIdxChanged() { grow.restart() } }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter; anchors.top: field.bottom; anchors.topMargin: 10
            width: parent.width + 80; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
            text: host.line; color: host.lineColor
            font.family: lay.pal.uiFont; font.pixelSize: lay.pal.tCap + 1
        }
        Text {
            visible: (host.users || []).length <= 1 && host.canSwitchMenu
            anchors.horizontalCenter: parent.horizontalCenter; anchors.top: field.bottom; anchors.topMargin: 34
            text: "switch user"; color: swMa.containsMouse ? lay.pal.text : lay.pal.muted
            font.family: lay.pal.mono; font.pixelSize: lay.pal.tCap
            MouseArea { id: swMa; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: host.interactive; onClicked: host.menuToggle("user") }
        }
        LoginMenu { host: lay.host; kind: "user"; anchors.horizontalCenter: parent.horizontalCenter; anchors.top: parent.bottom; anchors.topMargin: 8 }
    }

    // clock top left
    Column {
        visible: host.pClock || host.pDate
        anchors.left: parent.left; anchors.leftMargin: lay.m
        anchors.top: parent.top; anchors.topMargin: lay.m * 0.8
        spacing: 4
        Item {
            visible: host.pClock
            width: clk.width + (ap.visible ? ap.width + 8 : 0); height: clk.height
            Text {
                id: clk
                text: host.timeText; color: lay.pal.text
                font.family: lay.pal.serifFont; font.pixelSize: Math.round(lay.width * 0.052 * host.clockScale)
            }
            Text {
                id: ap
                visible: host.ampm !== ""
                x: clk.width + 8; y: clk.baselineOffset - baselineOffset
                text: host.ampm.toLowerCase(); color: lay.pal.muted
                font.family: lay.pal.serifFont; font.pixelSize: Math.round(lay.width * 0.016)
            }
        }
        Text {
            visible: host.pDate
            leftPadding: 3
            text: host.dateText; color: lay.pal.muted
            font.family: lay.pal.mono; font.pixelSize: lay.pal.tCap + 1
            font.capitalization: Font.AllUppercase; font.letterSpacing: 2.5
        }
    }

    // small mono text bottom right
    Column {
        id: corner
        anchors.right: parent.right; anchors.rightMargin: lay.m
        anchors.bottom: parent.bottom; anchors.bottomMargin: lay.m * 0.8
        spacing: 12
        LoginInfo { host: lay.host; anchors.right: parent.right; pixelSize: lay.pal.tCap + 1 }
        LoginWords { visible: host.pPower; host: lay.host; anchors.right: parent.right; pixelSize: lay.pal.tCap + 1; family: lay.pal.mono; spacing: 22 }
    }
    LoginMenu { host: lay.host; kind: "session"; anchors.right: corner.right; anchors.bottom: corner.top; anchors.bottomMargin: 8 }
}
