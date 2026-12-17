// The loading overlay: a small bar near the bottom while the island starts or reloads (scripts/load-overlay.sh).
// The fill is an ESTIMATE from how long the last load took; it stops at 95 % until the island says it is done.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root
    readonly property string home: Quickshell.env("HOME")
    property double t0: Date.now()
    property double expected: 0          // ms; 0 = never measured
    property string step: "Starting Halcyon"
    property double elapsed: 0
    property real progress: 0
    property bool finished: false
    property color bg: "#14161f"
    property color accent: "#9aa9d4"
    property color fg: "#dcdde8"

    FileView {
        path: root.home + "/.cache/island/palette.json"
        onLoaded: {
            try {
                var p = JSON.parse(text())
                if (p.bg) root.bg = p.bg
                if (p.accent) root.accent = p.accent
                if (p.text) root.fg = p.text
            } catch (e) {}
        }
    }
    FileView {
        id: state
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/halcyon-load"
        printErrors: false
        onLoaded: {
            var l = text().split("\n")
            if (l.length < 4) return
            root.t0 = Number(l[1]) || root.t0
            root.expected = Number(l[2]) || 0
            root.step = l[3]
        }
        onLoadFailed: root.finish()
    }
    function finish() {
        if (finished) return
        finished = true; progress = 1; step = "Ready"; quitT.start()
    }
    Timer {
        interval: 100; repeat: true; running: !root.finished; triggeredOnStart: true
        onTriggered: {
            state.reload()
            root.elapsed = Date.now() - root.t0
            var f = root.elapsed / (root.expected > 0 ? root.expected : 20000)
            if (!root.finished) root.progress = Math.min(0.95, f)
            // the island never answered (a load error): do not stay on the screen
            if (root.elapsed > 90000) Qt.quit()
        }
    }
    Timer { id: quitT; interval: 500; onTriggered: Qt.quit() }

    PanelWindow {
        anchors.bottom: true
        margins.bottom: 80
        implicitWidth: 360
        implicitHeight: 68
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "halcyon-loading"
        mask: Region {}                  // clicks go through it
        Rectangle {
            anchors.fill: parent
            radius: 20
            color: Qt.alpha(root.bg, 0.94)
            border.width: 1
            border.color: Qt.alpha(root.fg, 0.1)
            Text {
                x: 20; y: 14
                text: root.step
                color: root.fg
                font.pixelSize: 13
            }
            Text {
                anchors.right: parent.right; anchors.rightMargin: 20; y: 14
                text: Math.round(root.progress * 100) + "%  ·  " + Math.floor(root.elapsed / 1000) + " s"
                color: Qt.alpha(root.fg, 0.6)
                font.pixelSize: 12
            }
            Rectangle {
                x: 20; y: 44
                width: parent.width - 40; height: 6; radius: 3
                color: Qt.alpha(root.fg, 0.12)
                Rectangle {
                    width: parent.width * root.progress; height: parent.height; radius: 3
                    color: root.accent
                    Behavior on width { NumberAnimation { duration: 180 } }
                }
            }
        }
    }
}
