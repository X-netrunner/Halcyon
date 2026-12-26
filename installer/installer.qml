import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Halcyon graphical installer: pick options, press Install, watch the log. qs -p installer/installer.qml
// Layout and flow after Lucid's installer (MIT, Sn3akyy1).
ShellRoot {
    id: root
    readonly property color bg: "#101318"; readonly property color card: "#1a1f27"; readonly property color acc: "#8ab4f8"; readonly property color fg: "#e3e8f0"; readonly property color mut: "#8a93a3"
    readonly property string dir: Qt.resolvedUrl("..").toString().replace("file://", "")
    property bool running: false
    property bool done: false
    property real shown: 0
    property var opts: [
        { flag: "--no-packages", label: "System packages", sub: "pacman and AUR dependencies", on: true },
        { flag: "--no-drivers", label: "GPU drivers", sub: "Detect and install drivers and microcode", on: true },
        { flag: "--no-sysmode", label: "Sysmode hardening", sub: "Security CLI and services", on: true },
        { flag: "--no-safety-check", label: "Safety check", sub: "Startup safety scan", on: true },
        { flag: "--fast-build", label: "Fast build", sub: "Shorter Rust compile, slightly less optimised", on: false, positive: true },
        { flag: "--upgrade", label: "Full system upgrade", sub: "Run pacman -Syu first", on: false, positive: true }
    ]
    function args() {
        var a = ["-y"]
        for (var i = 0; i < opts.length; i++) { var o = opts[i]; if (o.positive ? o.on : !o.on) a.push(o.flag) }
        return a
    }
    Behavior on shown { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
    Process {
        id: proc
        running: false
        command: ["bash", root.dir + "install.sh"].concat(root.args())
        stdout: SplitParser { onRead: l => { log.append(l); root.shown = Math.min(0.95, root.shown + 0.004) } }
        stderr: SplitParser { onRead: l => log.append(l) }
        onExited: c => { root.running = false; root.done = c === 0; root.shown = c === 0 ? 1 : root.shown; log.append(c === 0 ? "— finished —" : "— failed (" + c + ") —") }
    }
    FloatingWindow {
        id: win
        title: "Install Halcyon"
        implicitWidth: 760; implicitHeight: 600
        color: root.bg
        ColumnLayout {
            anchors.fill: parent; anchors.margins: 28; spacing: 16
            Text { text: "Halcyon"; color: root.fg; font.pixelSize: 34; font.weight: Font.DemiBold }
            Text { text: root.running ? "Installing…" : root.done ? "All set. Log out and back in to start Halcyon." : "Choose what comes with it."; color: root.mut; font.pixelSize: 15 }
            Item {
                visible: !root.running && !root.done; Layout.fillWidth: true; Layout.fillHeight: true
                GridLayout {
                    anchors.fill: parent; columns: 2; rowSpacing: 10; columnSpacing: 10
                    Repeater {
                        model: root.opts.length
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 76; radius: 18
                            color: root.opts[index].on ? Qt.alpha(root.acc, 0.16) : root.card
                            scale: ma.pressed ? 0.97 : 1
                            Behavior on color { ColorAnimation { duration: 180 } }
                            Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
                            Column { anchors.verticalCenter: parent.verticalCenter; x: 18; spacing: 3
                                Text { text: root.opts[index].label; color: root.fg; font.pixelSize: 15; font.weight: Font.Medium }
                                Text { text: root.opts[index].sub; color: root.mut; font.pixelSize: 12 } }
                            Rectangle { width: 38; height: 22; radius: 11; anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                color: root.opts[index].on ? root.acc : "#2c3340"
                                Rectangle { width: 16; height: 16; radius: 8; y: 3; x: root.opts[index].on ? 19 : 3; color: root.opts[index].on ? root.bg : root.mut
                                    Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutBack } } } }
                            MouseArea { id: ma; anchors.fill: parent; onClicked: { var o = root.opts.slice(); o[index].on = !o[index].on; root.opts = o } }
                        }
                    }
                }
            }
            Rectangle { visible: root.running || root.done; Layout.fillWidth: true; height: 8; radius: 4; color: root.card
                Rectangle { width: parent.width * root.shown; height: 8; radius: 4; color: root.acc } }
            ScrollView {
                visible: root.running || root.done; Layout.fillWidth: true; Layout.fillHeight: true
                TextArea { id: log; readOnly: true; color: root.mut; font.family: "monospace"; font.pixelSize: 12; background: Rectangle { radius: 14; color: root.card }
                    onTextChanged: cursorPosition = length }
            }
            RowLayout { Layout.alignment: Qt.AlignRight; spacing: 10
                Rectangle { visible: !root.running; width: 130; height: 46; radius: 23; color: root.acc
                    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                    scale: bm.pressed ? 0.94 : 1
                    Text { anchors.centerIn: parent; text: root.done ? "Close" : "Install"; color: root.bg; font.pixelSize: 15; font.weight: Font.DemiBold }
                    MouseArea { id: bm; anchors.fill: parent; onClicked: { if (root.done) Qt.quit(); else { log.text = ""; root.running = true; proc.running = true } } } } }
        }
    }
}
