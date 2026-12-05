import QtQuick

// One usage bar with a tick where the limit is (the bar runs to 1.5 x the limit): the two meters of the Health page in StartupWindow.qml.
// It used to be an inline component of StartupWindow.qml; as its own file it no longer depends on how a given Qt version resolves inline
// components ("SwMeter is not a type"). It takes the palette and the "still" flag (Settings > Motion reduced) from the window.
Item {
    id: mt
    property var pal
    property bool still: false
    property string label: ""
    property string valueText: ""
    property string limitText: ""
    property real value: 0
    property real limit: 1
    property color tone: mt.pal.good
    implicitHeight: 34

    Text {
        anchors.left: parent.left; anchors.top: parent.top
        renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
        font.family: mt.pal.uiFont; font.pixelSize: mt.pal.tCap; color: mt.pal.muted
        text: mt.label
    }
    Text {
        anchors.right: parent.right; anchors.top: parent.top
        renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
        font.family: mt.pal.uiFont; font.pixelSize: mt.pal.tCap; color: mt.pal.text
        text: mt.valueText + "  /  " + mt.limitText
    }
    Rectangle {
        id: track
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        height: 6; radius: 3
        color: Qt.alpha(mt.pal.text, 0.07)
        Rectangle {
            height: parent.height; radius: 3
            width: parent.width * Math.max(0.01, Math.min(1, mt.value / (mt.limit * 1.5)))
            color: mt.tone
            Behavior on width { enabled: !mt.still; NumberAnimation { duration: mt.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: mt.pal.curveFx } }
            Behavior on color { enabled: !mt.still; ColorAnimation { duration: mt.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: mt.pal.curveFx } }
        }
        Rectangle { x: parent.width / 1.5 - 0.5; y: -2; width: 1; height: parent.height + 4; color: mt.pal.text; opacity: 0.5 }
    }
}
