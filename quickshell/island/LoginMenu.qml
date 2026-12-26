import QtQuick

// The small list the "Switch user" / desktop choice opens (the host's menuItems). Place it with anchors; it shows only while host.menu is `kind`.
Rectangle {
    id: m
    property var host
    property string kind: "user"
    readonly property var pal: host.pal
    visible: host.menu === kind
    width: 250
    // a long list (many desktops installed) scrolls instead of running off the screen
    readonly property real room: parent ? Math.max(120, parent.height * 0.5) : 400
    height: Math.min(col.height + 16, room)
    radius: 14
    color: Qt.alpha(pal.surface, 0.94)
    border.width: 1
    border.color: pal.line
    z: 30
    // pushed back inside whatever it is placed in, so no template can put it half off the screen
    transform: Translate {
        x: m.parent ? Math.max(12 - m.x, Math.min(0, m.parent.width - 12 - m.width - m.x)) : 0
        y: m.parent ? Math.max(12 - m.y, Math.min(0, m.parent.height - 12 - m.height - m.y)) : 0
    }
    Flickable {
        anchors.fill: parent
        contentWidth: width
        contentHeight: col.height + 16
        clip: true
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
    Column {
        id: col
        x: 8; y: 8
        width: parent.width - 16
        spacing: 2
        Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  x: 6; height: 22; verticalAlignment: Text.AlignVCenter; text: host.menuTitle; color: m.pal.muted; font.family: m.pal.uiFont; font.pixelSize: m.pal.tCap }
        Repeater {
            model: m.visible ? host.menuItems : []
            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                width: col.width; height: 40; radius: 10
                color: ma.containsMouse ? Qt.alpha(m.pal.accent, 0.2) : (modelData.current ? Qt.alpha(m.pal.accent, 0.1) : "transparent")
                Rectangle {
                    id: pic
                    visible: modelData.showPic === true
                    x: 8; anchors.verticalCenter: parent.verticalCenter
                    width: 26; height: 26; radius: 13
                    color: Qt.alpha(m.pal.surface, 0.9); border.width: 1; border.color: Qt.alpha(m.pal.accent, 0.5)
                    Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  anchors.centerIn: parent; text: modelData.initial || "?"; color: m.pal.accent; font.family: m.pal.uiFont; font.pixelSize: m.pal.tCap + 1; font.weight: Font.Medium }
                }
                Column {
                    anchors { left: parent.left; leftMargin: modelData.showPic === true ? 44 : 12; right: parent.right; rightMargin: 28; verticalCenter: parent.verticalCenter }
                    Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  width: parent.width; elide: Text.ElideRight; text: modelData.label; color: m.pal.text; font.family: m.pal.uiFont; font.pixelSize: m.pal.tBody; font.weight: modelData.current ? Font.Medium : Font.Normal }
                    Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  width: parent.width; elide: Text.ElideRight; visible: (modelData.sub || "") !== ""; text: modelData.sub || ""; color: m.pal.muted; font.family: m.pal.uiFont; font.pixelSize: m.pal.tCap }
                }
                Rectangle { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } width: 6; height: 6; radius: 3; color: m.pal.accent; visible: modelData.current === true }
                MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: host.interactive; onClicked: host.menuPick(row.index) }
            }
        }
    }
    }
}
