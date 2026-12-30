// ---- the small AI helpers (scripts/halcyon-ai.py). One-shot commands: nothing keeps running, and the script itself stops when the
// master AI switch is off (the brief then still works, in plain words, from your notes and Focus days).
import QtQuick
import Quickshell

Scope {
    id: root

    property var opt: ({})
    property bool quiet: false           // Gaming mode: no cards
    property bool locked: false
    function briefSoon() { briefT.restart() }

    readonly property string aiHelper: Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-ai.py"
    // the morning card: the first time the desktop is used each day (a while after login, or after an unlock), at most once a day
    function briefCard(now) {
        if (!now && opt.unusedRemind !== false && !quiet) Quickshell.execDetached(["python3", aiHelper, "unused", "--remind"])   // the script keeps it to once a month
        if (!now && (opt.aiBriefCard === false || quiet)) return
        Quickshell.execDetached(now ? ["python3", aiHelper, "brief", "--notify"] : ["python3", aiHelper, "brief", "--notify", "--once"])
    }
    Timer { id: briefT; interval: 20000; running: true; onTriggered: if (!root.locked) root.briefCard(false) }
    // a new QML error in this run of the island: explained once, as a notification (halcyon-ai.py remembers what it already explained)
    Timer {
        interval: 45000; running: true
        onTriggered: if (root.opt.aiExplain !== false) Quickshell.execDetached(["python3", root.aiHelper, "explain", "island", "--notify", "--if-new"])
    }
}
