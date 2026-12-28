// ---- the desktop is hidden under windows (Hyprland's window list for the wallpaper's screen: its workspace and an open special
// workspace cover >= 92 % of it). The moving stars and the desktop widgets stop drawing then; nobody sees them, and every star
// tick or widget update also made Hyprland re-blur the windows above. Re-checked after window events and every 5 s while they
// are on (a floating window's drag or resize sends no event). An event that can uncover it shows them again at once, before
// the check: a closed window never leaves an empty desktop for a moment.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Scope {
    id: root

    property string screenName: ""       // the monitor to check ("" = the first)
    property bool watching: false        // false = nothing runs and covered stays false
    property bool covered: false
    property string coverFocus: ""          // the focused window's address at the last activewindowv2
    property bool coverDirty: false         // an event came in after the running check started
    property real coverHoldUntil: 0         // after a workspace / special-workspace event nothing counts as "covered" for a moment (the widgets must not flash and vanish)
    property int coverStreak: 0             // "covered" has to be seen twice in a row before the widgets are hidden
    Connections {
        target: Hyprland
        enabled: root.watching
        function onRawEvent(event) {
            var n = event.name
            // activewindowv2 also comes on every title change of the focused window (a terminal's spinner: once a second);
            // only a focus change to another window counts
            if (n === "activewindowv2") { if (event.data === root.coverFocus) return; root.coverFocus = event.data }
            if (n === "openwindow" || n === "closewindow" || n === "movewindowv2" || n === "changefloatingmode" || n === "fullscreen"
                || n === "workspacev2" || n === "activespecial" || n === "activespecialv2" || n === "focusedmonv2" || n === "activewindowv2") {
                if (n !== "openwindow" && n !== "activewindowv2") root.covered = false
                if (n === "workspacev2" || n === "activespecial" || n === "activespecialv2" || n === "focusedmonv2") { root.coverHoldUntil = Date.now() + 1500; root.coverStreak = 0 }
                root.coverDirty = true          // a check that is running right now read the state from before this event: its answer is dropped
                coverT.restart()
            }
        }
    }
    Timer { id: coverLate; interval: 1600; onTriggered: coverT.restart() }          // looks again once the hold after a workspace switch is over
    Timer { id: coverT; interval: 300; onTriggered: { if (!coverProc.running) { root.coverDirty = false; coverProc.running = true } } }
    // the 5 s re-check is only for floating windows (dragging or resizing one sends no event); with none on screen it stops
    property bool coverFloating: true        // true until the first check: that check is what starts the watch
    Timer { interval: 5000; repeat: true; running: root.watching && root.coverFloating; triggeredOnStart: true; onTriggered: coverT.restart() }
    onWatchingChanged: { if (!watching) covered = false; else coverT.restart() }
    // "covered" can never stay stuck: while it is on, it is checked again every 2 s (the same way fsQuiet re-checks), so widgets come back
    // by themselves after a switch from a special workspace to a new one, even if an event was missed or read stale state
    Timer { interval: 2000; repeat: true; running: root.covered; onTriggered: coverT.restart() }
    Process {
        id: coverProc
        command: ["sh", "-c", "hyprctl -j monitors; echo; echo @@; hyprctl -j clients"]
        stdout: StdioCollector {
            onStreamFinished: {
                var cov = false
                try {
                    var parts = text.split("@@")
                    var mons = JSON.parse(parts[0]), wins = JSON.parse(parts[1])
                    var want = root.screenName
                    var m = null
                    for (var i = 0; i < mons.length; i++) if (mons[i].name === want || (!m && want === "")) m = mons[i]
                    if (m) {
                        var sc = m.scale || 1, mw = m.width / sc, mh = m.height / sc
                        if (m.transform % 2 === 1) { var tmp = mw; mw = mh; mh = tmp }
                        // only the normal workspace counts: a special workspace (music, tasks, scratchpad) floats over the desktop, which stays visible
                        // around it (and is back as soon as it closes), so it must never switch the widgets off
                        var ws = [m.activeWorkspace ? m.activeWorkspace.id : -999]
                        var rects = [], floating = false
                        for (var j = 0; j < wins.length; j++) {
                            var c = wins[j]
                            if (!c.mapped || c.hidden || !c.workspace || ws.indexOf(c.workspace.id) < 0) continue
                            rects.push([c.at[0] - m.x, c.at[1] - m.y, c.size[0], c.size[1]])
                            if (c.floating) floating = true
                        }
                        root.coverFloating = floating
                        // sample a 24 x 15 grid of the screen: the share of points under some window
                        var hit = 0, tot = 0
                        for (var gy = 0; gy < 15; gy++) for (var gx = 0; gx < 24; gx++) {
                            var px = (gx + 0.5) * mw / 24, py = (gy + 0.5) * mh / 15
                            tot++
                            for (var r = 0; r < rects.length; r++) {
                                var q = rects[r]
                                if (px >= q[0] && px < q[0] + q[2] && py >= q[1] && py < q[1] + q[3]) { hit++; break }
                            }
                        }
                        cov = hit / tot >= 0.92
                    }
                } catch (e) {}
                // an event (workspace switch ...) arrived while this check ran: it describes the old workspace, so it must not hide the
                // widgets of the new one (they showed for a moment and then vanished); check again instead
                if (root.coverDirty) { coverT.restart(); return }
                if (!cov || !root.watching) { root.coverStreak = 0; root.covered = false; return }
                // covered: not while a workspace switch is still settling, and only when two checks in a row agree
                if (Date.now() < root.coverHoldUntil) { root.coverStreak = 0; coverLate.restart(); return }
                root.coverStreak = Math.min(3, root.coverStreak + 1)
                if (root.coverStreak >= 2) root.covered = true
                else coverT.restart()
            }
        }
    }
}
