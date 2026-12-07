import QtQuick

// The command groups of the ">" list: All / Desktop / System / Security / Tools / Games / Power (it used to be an inline component of
// Launcher.qml). Security only shows while the firewall or the antivirus is installed.
Row {
    id: tabs
    property var pal
    property string category: "all"
    property bool securityOn: false
    signal picked(string id)
    spacing: 4
    Repeater {
        model: [
            { id: "all", label: "All" },
            { id: "desktop", label: "Desktop" },
            { id: "system", label: "System" },
            { id: "security", label: "Security" },
            { id: "tools", label: "Tools" },
            { id: "games", label: "Games" },
            { id: "power", label: "Power" }
        ]
        delegate: Rectangle {
            id: tab
            required property var modelData
            readonly property bool activeCat: tabs.category === modelData.id
            visible: modelData.id !== "security" || tabs.securityOn
            height: tabs.pal.zen ? 22 : 20
            width: catText.implicitWidth + (tabs.pal.zen ? 20 : 16)
            radius: height / 2
            color: activeCat ? (tabs.pal.zen ? tabs.pal.chosenFill : Qt.alpha(tabs.pal.accent, 0.20)) : (catMa.containsMouse ? Qt.alpha(tabs.pal.text, 0.08) : Qt.alpha(tabs.pal.text, tabs.pal.zen ? 0.04 : 0.03))
            border.width: tabs.pal.bw
            border.color: activeCat ? Qt.alpha(tabs.pal.accent, 0.45) : Qt.alpha(tabs.pal.lineSoft, 0.4)
            Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
            Behavior on border.color { ColorAnimation { duration: 120; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }

            LText {
                id: catText
                pal: tabs.pal
                anchors.centerIn: parent
                text: modelData.label
                font.pixelSize: tabs.pal.zen ? 11 : 10
                font.weight: tab.activeCat ? Font.Medium : Font.Normal
                color: tab.activeCat ? (tabs.pal.zen ? tabs.pal.chosenText : tabs.pal.accent) : (catMa.containsMouse ? tabs.pal.text : tabs.pal.muted)
                Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
            }
            MouseArea {
                id: catMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: tabs.picked(modelData.id)
            }
        }
    }
}
