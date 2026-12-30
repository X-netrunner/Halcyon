import QtQuick
import Quickshell
import Quickshell.Wayland

// The "now playing" overlay for the game launcher (hgl). While a game runs it is a slim side bar tucked into the left (or right)
// edge: only a line shows. Touch it and the bar springs out (GameNotch.qml draws it); it tucks back once the pointer leaves.
// Stop is held for 0.9 s. Overlay layer, never takes the keyboard, click-through outside the bar.
// shell.qml feeds it from `island gamestart / gameend` (IPC, called by `hgl run`); Stop asks shell.qml to run `hgl stop`.
// No game running = no window at all (LazyLoader), so it costs nothing when you are not playing.
Scope {
    id: root
    property var pal
    property var env: null              // the shell: isRecording, micMuted, dnd, opt and the actions
    property bool running: false
    property string name: ""
    property double since: 0            // unix seconds the game started
    property bool lean: false
    property bool enabled: true
    signal stopRequested()

    readonly property bool right: !!(env && env.opt && env.opt.gamePillSide === "r")     // l (default) | r
    readonly property bool recording: !!(env && env.isRecording)
    readonly property bool micMuted: !!(env && env.micMuted)
    readonly property bool dnd: !!(env && env.dnd)
    readonly property string home: Quickshell.env("HOME")

    property double nowSecs: Date.now() / 1000
    function fmt(secs) {
        var s = Math.max(0, Math.floor(secs))
        var h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), r = s % 60
        function p(n) { return (n < 10 ? "0" : "") + n }
        return h > 0 ? h + ":" + p(m) + ":" + p(r) : p(m) + ":" + p(r)
    }
    function otherSide() {
        if (env && typeof env.setOpt === "function") env.setOpt("gamePillSide", right ? "l" : "r")
    }
    function act(id) {
        switch (id) {
        case "record": if (env) env.toggleRecording(); break
        case "shot": Quickshell.execDetached(["python3", home + "/.config/Halcyon/scripts/halcyon-shot.py", "full", "both"]); break
        case "discord":
            // a running Vesktop / Discord just raises its window when started again; there you pick the game in Go Live / Share screen
            Quickshell.execDetached(["sh", "-c", "for a in vesktop discord discord-canary; do command -v \"$a\" >/dev/null && exec \"$a\"; done; "
                                     + "for f in dev.vencord.Vesktop com.discordapp.Discord; do flatpak info \"$f\" >/dev/null 2>&1 && exec flatpak run \"$f\"; done; "
                                     + "notify-send -a Halcyon 'Discord' 'Neither Vesktop nor Discord is installed'"])
            break
        case "mic": Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"]); break
        case "dnd": if (env) env.setDnd(!env.dnd); break
        case "move": otherSide(); break
        case "stop": root.stopRequested(); break
        }
    }

    LazyLoader {
        active: root.running && root.enabled
        PanelWindow {
            id: win
            // the whole height of the edge, fixed size: the tab and the panel move inside it, the mask keeps the rest click-through
            anchors { top: true; bottom: true; left: !root.right; right: root.right }
            implicitWidth: 350
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "island-game"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region { item: notch.hitItem }

            // the clock only ticks while the overlay exists
            Timer {
                interval: 1000; repeat: true; running: true; triggeredOnStart: true
                onTriggered: root.nowSecs = Date.now() / 1000
            }
            // out = the chip has slid out of the edge. It shows for a few seconds when the game starts (so you know where it is),
            // then tucks in; touching the sliver brings it out after a short moment (a pointer flicking past does not), and it
            // tucks back in a little after the pointer has left. 
            property bool out: true
            Timer { id: tuckT; interval: 4000; running: true; onTriggered: if (!notch.hovered) win.out = false }
            Timer { id: peekT; interval: 180; onTriggered: if (notch.hovered) win.out = true }
            GameNotch {
                id: notch
                width: parent.width
                height: 420
                y: Math.max(12, Math.min(Math.round((win.height - height) / 2), win.height - height - 12))
                pal: root.pal
                atRight: root.right
                tucked: !win.out
                recording: root.recording
                micMuted: root.micMuted
                dnd: root.dnd
                lean: root.lean
                name: root.name
                time: root.fmt(root.nowSecs - root.since)
                onPicked: id => root.act(id)
                onHoveredChanged: {
                    if (hovered) { tuckT.stop(); if (!win.out) peekT.restart() }
                    else { peekT.stop(); tuckT.interval = 700; tuckT.restart() }
                }
            }
        }
    }
}
