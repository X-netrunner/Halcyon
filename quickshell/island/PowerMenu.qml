import QtQuick
import Quickshell
import Quickshell.Wayland

// Power button -> everything behind blurs and the session options appear in the middle of the screen.
//   click an option (restart / shut down / log out ask "Sure?" first)   L lock  S sleep  O log out  R restart  P shut down
//   Esc or a click anywhere else closes it
Scope {
    id: root
    property var pal
    property bool stars: true             // constellations in this box (Settings > Constellations)
    property int flyCount: 0              // moving stars drifting in this box (0 = none): set by shell.qml from Resource use
    property int flyLoop: 150000          // ms for one slow pass of them
    property string sysmode: ""
    property var starData: null
    property bool profileStars: true
    property bool blurOn: true             // the compositor blurs what is behind (Resource use: Low turns blur off); without it the dim is stronger
    property bool open: false
    // the window stays a moment after it closes, so its fade-out plays (it used to vanish at once)
    property bool linger: false
    Connections { target: root; function onOpenChanged() { if (!root.open) { root.linger = true; lingerT.restart() } } }
    Timer { id: lingerT; interval: (root.pal ? root.pal.dMed : 300) + 80; onTriggered: root.linger = false }
    property string pending: ""
    signal session(string action)

    property string clock: ""
    function show() { pending = ""; clock = Qt.formatDateTime(new Date(), "HH:mm"); open = true }
    function hide() { open = false; pending = "" }
    function toggle() { if (open) hide(); else show() }
    function pick(id, confirm) {
        if (confirm && pending !== id) { pending = id; confirmT.restart(); return }
        hide()
        root.session(id)
    }
    Timer { id: confirmT; interval: 3000; onTriggered: root.pending = "" }

    readonly property var items: [
        { id: "lock",     label: "Lock",      glyph: 0xF033E, confirm: false, key: Qt.Key_L },
        { id: "suspend",  label: "Sleep",     glyph: 0xF04B2, confirm: false, key: Qt.Key_S },
        { id: "logout",   label: "Log out",   glyph: 0xF0343, confirm: true,  key: Qt.Key_O },
        { id: "reboot",   label: "Restart",   glyph: 0xF0709, confirm: true,  key: Qt.Key_R },
        { id: "shutdown", label: "Shut down", glyph: 0xF0425, confirm: true,  key: Qt.Key_P }
    ]

    LazyLoader {
        active: root.open || root.linger
        PanelWindow {
            id: win
            visible: true
            anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "island-power"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Item {
            id: fade
            anchors.fill: parent
            opacity: root.open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
            focus: root.open
            Keys.onPressed: e => {
                if (e.key === Qt.Key_Escape) { root.hide(); e.accepted = true; return }
                for (var i = 0; i < root.items.length; i++)
                    if (root.items[i].key === e.key) { root.pick(root.items[i].id, root.items[i].confirm); e.accepted = true }
            }

            // dim + (compositor) blur of everything behind; the layer rule in hyprland/rules.lua turns the blur on, and it follows
            // Settings > Performance > Resource use (Low: no blur at all, Medium / High: blurred, wider and more passes on High).
            // Without blur the dim is stronger, so the options still read.
            Rectangle { anchors.fill: parent; color: Qt.alpha(root.pal.bg, root.blurOn ? 0.38 : 0.78) }
            MouseArea { anchors.fill: parent; onClicked: root.hide() }

            Backdrop { visible: (root.open || fade.opacity > 0.01) && root.stars; anchors.fill: parent; pal: root.pal; mode: root.sysmode; avatarStars: root.starData; profileStars: root.profileStars; dots: 26; artStrength: 0.8; artFit: 0.7 }
            BarStars { anchors.fill: parent; anchors.margins: 12; pal: root.pal; count: root.flyCount; loopMs: root.flyLoop; sizeScale: 1.3; active: root.open; visible: (root.open || fade.opacity > 0.01) && root.flyCount > 0 }

            Column {
                anchors.centerIn: parent
                spacing: 32
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.clock
                    color: root.pal.text
                    font.family: root.pal.uiFont
                    font.pixelSize: 54
                    font.weight: Font.Light
                    opacity: 0.9
                }
                Row {
                    spacing: 24
                    anchors.horizontalCenter: parent.horizontalCenter
                    Repeater {
                        model: root.items
                        delegate: Item {
                            required property var modelData
                            width: 104; height: 128
                            readonly property bool sure: root.pending === modelData.id
                            readonly property bool hot: ma.containsMouse || sure
                            Rectangle {
                                id: node
                                width: 96; height: 96; radius: 28
                                anchors.horizontalCenter: parent.horizontalCenter
                                scale: ma.pressed ? 0.95 : (hot ? 1.06 : 1)
                                Behavior on scale { NumberAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                                // new: soft tiles, the one under the pointer lifts into the accent wash; "sure?" is solid accent
                                color: root.pal.zen ? (sure ? root.pal.primary : hot ? root.pal.chosenFill : Qt.alpha(root.pal.text, 0.07))
                                     : sure ? Qt.alpha(root.pal.accent, 0.30) : Qt.alpha(root.pal.surface, 0.95)
                                border.width: root.pal.zen ? 0 : 1.5
                                border.color: Qt.alpha(root.pal.accent, hot ? 0.95 : 0.35)
                                Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                                Behavior on border.color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    anchors.centerIn: parent
                                    text: String.fromCodePoint(modelData.glyph)
                                    color: root.pal.zen && sure ? root.pal.primaryText : hot ? (root.pal.zen ? root.pal.chosenText : root.pal.accent) : root.pal.text
                                    font.family: root.pal.font
                                    font.pixelSize: 36
                                }
                            }
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                anchors.top: node.bottom
                                anchors.topMargin: 14
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: sure ? "Sure?" : modelData.label
                                color: sure ? root.pal.accent : root.pal.muted
                                font.family: root.pal.uiFont
                                font.pixelSize: root.pal.tBody
                                font.weight: sure ? Font.Medium : Font.Normal
                            }
                            MouseArea {
                                id: ma
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: root.pick(modelData.id, modelData.confirm)
                            }
                        }
                    }
                }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Esc to cancel"
                    color: Qt.alpha(root.pal.muted, 0.7)
                    font.family: root.pal.uiFont
                    font.pixelSize: root.pal.tCap
                }
            }
        }
    }
}
}
