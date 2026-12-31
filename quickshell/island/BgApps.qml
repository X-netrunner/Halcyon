import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray

// Bottom-left box: the apps that are open in the background right now, i.e. the ones that sit in the system tray
// after their window is closed (Spotify, Discord, Telegram, ...). Nothing else is listed.
// Each app gets its own options: "Open" raises it, "Options" expands the menu the app itself offers (Settings, Quit, ...).
// The list comes straight from the StatusNotifier tray, so any app that lives in the background shows up without
// being added anywhere. Apps that only run for the shell itself (network / bluetooth applets) are left out: `hiddenIds`.
Glass {
    id: root
    property bool active: false             // the box is open (set by shell.qml)
    property var hiddenIds: ["nm-applet", "blueman", "blueman-applet", "network-manager-applet", "nm-tray"]

    function isHidden(it) {
        var id = String(it.id || "").toLowerCase()
        for (var i = 0; i < hiddenIds.length; i++) if (id === hiddenIds[i]) return true
        return false
    }
    function name(it) {
        var t = String(it.tooltipTitle || it.title || "")
        if (t === "") t = String(it.id || "App")
        return t
    }
    readonly property var visibleApps: {
        var v = SystemTray.items.values, res = []
        for (var i = 0; i < v.length; i++) if (!isHidden(v[i])) res.push(v[i])
        return res
    }
    readonly property int count: visibleApps.length

    width: pal.boxW
    height: implicitHeight
    implicitHeight: col.implicitHeight + 2 * pad
    readonly property int pad: pal.boxPad
    radius: pal.rXl
    property bool flat: false          // Lumen: rows are flat tonal cards, no outlines
    opacityBody: pal.glassSolid - 0.06

    onActiveChanged: if (!active) closeAll.restart()
    Timer { id: closeAll; interval: 1; onTriggered: root.collapseAll() }
    signal collapseAll()
    signal opened()                         // "Open" raised an app (the pop-out next to a rail closes itself on it)

    MouseArea { anchors.fill: parent }      // swallow clicks

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.pad
        spacing: 12

        // ---- header: the title and how many apps are alive
        // The title is centred on the BOX (not on what is left beside the badge): the badge is pinned to the right edge, over
        // the title's row, and takes no room from it. (A padding that guessed the badge's width was wrong whenever the badge
        // was a small dot or hidden, so the word sat off the middle.)
        Item {
            Layout.fillWidth: true
            implicitHeight: Math.max(bgTitle.implicitHeight, bgBadge.implicitHeight)
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                id: bgTitle
                anchors.verticalCenter: parent.verticalCenter
                x: root.pal.centred ? Math.round((parent.width - implicitWidth) / 2) : 0
                width: Math.min(implicitWidth, parent.width)
                text: root.pal.cap("BACKGROUND")
                color: root.pal.muted
                font.family: root.pal.uiFont; font.pixelSize: 12; font.weight: Font.Medium; font.letterSpacing: 0
            }
            Badge {
                id: bgBadge
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                pal: root.pal; count: root.count; size: 20; soft: true
            }
        }

        // ---- nothing running
        ColumnLayout {
            visible: root.count === 0
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? -1 : 0
            Layout.topMargin: visible ? 10 : 0; Layout.bottomMargin: visible ? 10 : 0
            spacing: 4
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: "Nothing running"
                color: root.pal.textSoft
                font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; font.weight: Font.Medium
            }
        }

        // ---- the list: scrolls when there are many apps, so the box never grows off the screen
        Flickable {
            id: scroller
            visible: root.count > 0
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? Math.min(list.implicitHeight, 380) : 0
            contentWidth: width
            contentHeight: list.implicitHeight
            clip: true
            RubberBand { pal: root.pal }
            interactive: list.implicitHeight > 380

            ColumnLayout {
                id: list
                width: scroller.width
                spacing: 8

                Repeater {
                    model: root.visibleApps
                    delegate: ColumnLayout {
                        id: appRow
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 6
                        property bool showMenu: false
                        Connections { target: root; function onCollapseAll() { appRow.showMenu = false } }

                        Rectangle {
                            id: card
                            Layout.fillWidth: true
                            implicitHeight: 60
                            radius: root.radius - root.pad
                            color: Qt.alpha(root.pal.surface, hov.containsMouse ? 0.95 : 0.8)
                            border.width: root.flat || (root.pal.zen && !(appRow.showMenu)) ? 0 : 1
                            border.color: appRow.showMenu ? Qt.alpha(root.pal.accent, 0.40) : root.pal.lineSoft
                            Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                            Behavior on border.color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }

                            MouseArea { id: hov; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 11
                                anchors.rightMargin: 10
                                spacing: 12

                                // the app's icon on a small tile; the status dot sits on its corner
                                Item {
                                    Layout.preferredWidth: 38
                                    Layout.preferredHeight: 38
                                    Layout.alignment: Qt.AlignVCenter
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 8
                                        color: Qt.alpha(root.pal.bg, 0.55)
                                        border.width: root.flat || root.pal.calm ? 0 : 1
                                        border.color: root.pal.lineSoft
                                    }
                                    Image {
                                        anchors.centerIn: parent
                                        width: 24; height: 24
                                        sourceSize.width: 48; sourceSize.height: 48
                                        source: appRow.modelData.icon
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                    }
                                    Rectangle {
                                        id: dot
                                        anchors.right: parent.right; anchors.bottom: parent.bottom
                                        anchors.rightMargin: -3; anchors.bottomMargin: -3
                                        width: 11; height: 11; radius: 6
                                        color: appRow.modelData.status === 2 ? root.pal.accent2 : root.pal.accent   // 2 = NeedsAttention
                                        border.width: 2
                                        border.color: Qt.rgba(root.pal.surface.r, root.pal.surface.g, root.pal.surface.b, 1)
                                        SequentialAnimation on opacity {
                                            loops: Animation.Infinite; running: root.active && root.pal.motion > 0.3
                                            NumberAnimation { to: 0.45; duration: 1400; easing.type: Easing.InOutSine }
                                            NumberAnimation { to: 1.0; duration: 1400; easing.type: Easing.InOutSine }
                                        }
                                    }
                                }

                                // name + one quiet line under it
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 1
                                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: root.name(appRow.modelData)
                                        color: root.pal.text
                                        font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; font.weight: Font.Medium
                                    }
                                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        visible: appRow.modelData.status === 2       // the list itself says they run in the background
                                        text: "Needs your attention"
                                        color: appRow.modelData.status === 2 ? root.pal.accent2 : root.pal.mutedHi
                                        font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap
                                    }
                                }

                                Chip {
                                    Layout.alignment: Qt.AlignVCenter
                                    pal: root.pal; implicitHeight: 28; label: "Open"; on: true
                                    // some tray apps only offer a menu (activate() does nothing for them): "Open" shows that menu instead of doing nothing
                                    onClicked: { if (appRow.modelData.onlyMenu === true && appRow.modelData.hasMenu) appRow.showMenu = true; else { appRow.modelData.activate(); root.opened() } }
                                }
                                // round "more" button (three dots): the app's own menu; right click = the app's secondary action
                                Rectangle {
                                    visible: appRow.modelData.hasMenu
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredWidth: 28; Layout.preferredHeight: 28
                                    radius: 14
                                    color: appRow.showMenu ? Qt.alpha(root.pal.accent, 0.18) : (moreMa.containsMouse ? Qt.alpha(root.pal.surfaceHi, 0.9) : Qt.alpha(root.pal.surface, 0.8))
                                    border.width: root.flat || (root.pal.zen && !(appRow.showMenu)) ? 0 : 1
                                    border.color: appRow.showMenu ? Qt.alpha(root.pal.accent, 0.40) : root.pal.lineSoft
                                    scale: moreMa.pressed ? 0.95 : 1
                                    Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                                    Behavior on scale { NumberAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 4
                                        Repeater {
                                            model: 3
                                            Rectangle { width: 3; height: 3; radius: 1.5; color: appRow.showMenu ? root.pal.accent : root.pal.muted }
                                        }
                                    }
                                    MouseArea {
                                        id: moreMa
                                        anchors.fill: parent
                                        anchors.margins: -2
                                        hoverEnabled: true
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        onClicked: mouse => { if (mouse.button === Qt.RightButton) appRow.modelData.secondaryActivate(); else appRow.showMenu = !appRow.showMenu }
                                    }
                                }
                            }
                        }

                        // the app's own menu (includes its Quit)
                        Rectangle {
                            visible: appRow.showMenu && appRow.modelData.hasMenu
                            Layout.fillWidth: true
                            implicitHeight: menu.implicitHeight + 12
                            radius: root.radius - root.pad
                            color: root.pal.box(Qt.alpha(root.pal.surface, 0.55))
                            border.width: root.flat || root.pal.calm ? 0 : 1
                            border.color: root.pal.lineSoft
                            TrayMenu {
                                id: menu
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
                                pal: root.pal
                                handle: appRow.showMenu ? appRow.modelData.menu : null
                                onDone: appRow.showMenu = false
                            }
                        }
                    }
                }
            }
        }
    }
}
