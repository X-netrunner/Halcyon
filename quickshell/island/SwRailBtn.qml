import QtQuick

// Part of StartupWindow.qml. Its own file, not an inline component: inline components of that window fail to resolve on some Qt builds
// ("SwRailBtn is not a type"). The palette (and the "still" flag, Settings > Motion reduced) come from the window.
// one icon of the rail: 40 x 40, no words; the name shows in a tooltip beside it after a short pause
Item {
    id: rb
    property var pal
    property bool still: false
    property int glyph: 0
    property string label: ""
    property bool active: false
    property Item glide: null             // the rail's shared pill; it then draws the highlight
    function claim() { if (active && glide) glide.target = rb }
    onActiveChanged: claim()
    Component.onCompleted: claim()
    property bool flag: false            // a small dot on the icon (Health: over a limit)
    property int count: 0                // a small number on the icon, only when above 0
    property bool tipOn: false
    signal clicked()
    width: 40; height: 40
    Rectangle {
        anchors.fill: parent
        radius: 12
        color: rb.active && !rb.glide ? Qt.alpha(rb.pal.accent, 0.14) : "transparent"
        Behavior on color { enabled: !rb.still; SwCol { pal: rb.pal } }
    }
    Text {
        anchors.centerIn: parent
        renderType: Text.QtRendering
        font.hintingPreference: Font.PreferNoHinting
        text: String.fromCodePoint(rb.glyph)
        font.family: rb.pal.font
        font.pixelSize: 18
        color: rb.active ? rb.pal.accent : (rbMa.containsMouse ? rb.pal.text : rb.pal.muted)
        Behavior on color { enabled: !rb.still; SwCol { pal: rb.pal } }
    }
    Rectangle { visible: rb.flag; x: 26; y: 7; width: 8; height: 8; radius: 4; color: rb.pal.bad }
    Rectangle {
        visible: rb.count > 0
        x: 24; y: 3
        width: Math.max(15, cnt.implicitWidth + 8); height: 15; radius: 7.5
        color: rb.pal.wash3
        SwText { pal: rb.pal; id: cnt; anchors.centerIn: parent; text: rb.count; font.pixelSize: rb.pal.tCap - 1; font.weight: Font.Medium }
    }
    transform: PressShrink { pal: rb.pal; area: rbMa; still: rb.still }
    MouseArea {
        id: rbMa
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: rb.clicked()
        onContainsMouseChanged: { if (containsMouse) tipT.restart(); else { tipT.stop(); rb.tipOn = false } }
    }
    Timer { id: tipT; interval: 420; onTriggered: rb.tipOn = true }
    Tip { pal: rb.pal; target: rb; text: rb.label; side: "right"; shown: rb.tipOn }
}
