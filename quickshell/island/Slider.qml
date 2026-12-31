import QtQuick

// Horizontal slider, value 0..1. Emits moved() while you drag.
Item {
    id: root
    property var pal
    property string glyph: ""
    property real value: 0
    property bool dimmed: false
    property string readout: ""        // text shown instead of the percentage (e.g. "18 px")
    signal moved(real v)
    signal glyphClicked()          // click the icon (mute / unmute)

    property bool dragging: false
    property real local: 0
    readonly property real shown: dragging ? local : value

    implicitHeight: 34

    GlyphFade { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        id: ico
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: 22
        glyph: root.glyph
        color: root.dimmed ? root.pal.muted : root.pal.accent
        font.family: root.pal.font
        font.pixelSize: 17
        transform: PressShrink { pal: root.pal; area: pressMa }
        PressTint { pal: root.pal; area: pressMa }
        MouseArea { hoverEnabled: true; id: pressMa; anchors.fill: parent; anchors.margins: -8; onClicked: root.glyphClicked() }
    }
    Text { font.features: ({ "zero": 1 }); font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        id: pct
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 56
        horizontalAlignment: Text.AlignRight
        text: root.readout !== "" ? root.readout : Math.round(root.shown * 100) + "%"
        color: root.pal.muted
        font.family: root.pal.uiFont
        font.pixelSize: root.pal.tCap
        font.weight: Font.Medium
    }
    // Lucid-style (MIT, Sn3akyy1): split track, gap, standing handle, hover grow
    Item {
        id: sl
        transform: RubberStretch { pal: root.pal; over: area.over; length: sl.width; breadth: sl.height }
        anchors.left: ico.right
        anchors.leftMargin: 10
        anchors.right: pct.left
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        height: 32
        readonly property bool hot: area.containsMouse || area.pressed
        readonly property real th: 18 + (hot ? 2 : 0)
        readonly property real hw: area.pressed ? 2 : (hot ? 6 : 4)
        readonly property real hx: hw / 2 + Math.min(1, Math.max(0, root.shown)) * (width - hw)
        readonly property color on: root.dimmed ? root.pal.mutedSoft : root.pal.accent
        readonly property real gap: 5

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, sl.hx - sl.hw / 2 - sl.gap)
            height: sl.th
            visible: width > 0.5
            color: sl.on
            topLeftRadius: height / 2; bottomLeftRadius: height / 2
            topRightRadius: 2; bottomRightRadius: 2
            Behavior on width { enabled: !root.dragging; NumberAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
            Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            x: sl.hx + sl.hw / 2 + sl.gap
            width: Math.max(0, sl.width - x)
            height: sl.th
            visible: width > 0.5
            color: (sl.hot ? root.pal.wash3 : root.pal.wash2)
            topRightRadius: height / 2; bottomRightRadius: height / 2
            topLeftRadius: 2; bottomLeftRadius: 2
            Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 120 } }
            Rectangle { width: 4; height: 4; radius: 2; color: sl.on; anchors.right: parent.right; anchors.rightMargin: 7; anchors.verticalCenter: parent.verticalCenter; visible: parent.width > 14 }
        }
        Rectangle {
            x: sl.hx - width / 2
            anchors.verticalCenter: parent.verticalCenter
            width: sl.hw
            height: 28 + (sl.hot ? 4 : 0)
            radius: width / 2
            color: sl.on
            Behavior on width { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            property real over: 0
            function setFrom(x) {
                over = x < 0 ? x : Math.max(0, x - width)
                root.local = Math.max(0, Math.min(1, (x - sl.hw / 2) / Math.max(1, width - sl.hw)))
                root.moved(root.local)
            }
            onPressed: m => { root.dragging = true; setFrom(m.x) }
            onPositionChanged: m => { if (pressed) setFrom(m.x) }
            onReleased: { root.dragging = false; over = 0 }
            onCanceled: { root.dragging = false; over = 0 }
        }
    }
}
