// The loading screen: the whole screen blurred, the load in the middle, while the island starts or reloads (scripts/load-overlay.sh).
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
    property color accent2: "#c4a7e7"
    property color fg: "#dcdde8"

    FileView {
        path: root.home + "/.cache/island/palette.json"
        onLoaded: {
            try {
                var p = JSON.parse(text())
                if (p.bg) root.bg = p.bg
                if (p.accent) root.accent = p.accent
                if (p.accent2) root.accent2 = p.accent2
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
        finished = true; progress = 1; if (step !== "Reload failed") step = "Ready"; quitT.start()
    }
    Timer {
        interval: 100; repeat: true; running: !root.finished; triggeredOnStart: true
        onTriggered: {
            state.reload()
            root.elapsed = Date.now() - root.t0
            var f = root.elapsed / (root.expected > 0 ? root.expected : 20000)
            if (!root.finished) root.progress = Math.min(0.95, f)
            // the island never answered (a load error): do not stay on the screen
            var limit = root.expected > 0 ? Math.min(90000, Math.max(30000, root.expected * 3)) : 90000
            if (root.elapsed > limit) Qt.quit()
        }
    }
    Timer { id: quitT; interval: 800; onTriggered: Qt.quit() }

    property string theme: "tideline"            // Settings > Splash: the look of the middle (LoadTheme.qml)
    property bool shown: false                  // fades the screen in, and out when the load is over
    Component.onCompleted: shown = true

    FileView {
        path: root.home + "/.local/state/island/settings.json"
        printErrors: false
        onLoaded: {
            try {
                var t = JSON.parse(text()).opt.loadTheme
                if (["starlight", "constellation", "tideline", "orbit", "card"].indexOf(t) >= 0) root.theme = t
            } catch (e) {}
        }
    }

    // the whole screen: Hyprland blurs everything under this layer (hyprland/rules.lua), a veil darkens it, the load sits in the middle
    PanelWindow {
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "halcyon-loading"
        mask: Region {}                  // clicks go through it
        Item {
            anchors.fill: parent
            opacity: root.shown && !root.finished ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
            Rectangle { anchors.fill: parent; color: Qt.alpha(root.bg, 0.45) }
            LoadTheme {
                anchors.centerIn: parent
                scale: root.shown && !root.finished ? 1 : 1.04
                Behavior on scale { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
                theme: root.theme
                progress: root.progress
                step: root.step
                elapsed: root.elapsed
                accent: root.accent
                accent2: root.accent2
                fg: root.fg
                bg: root.bg
            }
        }
    }
}
