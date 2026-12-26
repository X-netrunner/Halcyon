import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Keeps Lumen in step with Halcyon:
//   caffeine   the bar's keep-awake toggle and Halcyon's caffeine are one switch (scripts/caffeine.sh is the truth)
//   buttons    Settings and the lock editor open Halcyon's own windows
//   calendar   everything on Halcyon's calendar (linked calendars, timed notes, birthdays, holidays) shows in the bar's calendar
Scope {
    id: root

    readonly property string halcyon: Quickshell.env("HOME") + "/.config/Halcyon"
    property bool applying: false          // true while this file writes Prefs, so the change is not sent back
    property double guard: 0               // after a toggle in the bar, ignore the poll until the script has acted

    // ---- caffeine
    Process {
        id: poll
        command: ["bash", root.halcyon + "/scripts/caffeine.sh", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (Date.now() < root.guard) return;
                const on = text.trim() === "on";
                if (Prefs.idleKeepAwake === on) return;
                root.applying = true;
                Prefs.idleKeepAwake = on;
                root.applying = false;
            }
        }
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!poll.running) poll.running = true
    }

    Connections {
        target: Prefs

        function onIdleKeepAwakeChanged() {
            if (root.applying) return;
            root.guard = Date.now() + 2500;
            Quickshell.execDetached(["bash", root.halcyon + "/scripts/caffeine.sh", Prefs.idleKeepAwake ? "on" : "off"]);
        }
    }

    // ---- buttons that opened Lucid's own windows (cut from this copy): open Halcyon's instead
    function halcyonCall(fn, arg) {
        const cmd = ["quickshell", "ipc", "-p", root.halcyon + "/quickshell/island", "call", "island", fn];
        if (arg !== undefined) cmd.push(arg);
        Quickshell.execDetached(cmd);
    }

    Connections {
        target: Prefs

        function onSettingsRequested(page) { root.halcyonCall("settings"); }
        function onLockEditorRequested(preview) { root.halcyonCall("builder"); }
        function onNotificationsClearRequested() { root.halcyonCall("clearnotifs"); }
    }

    // ---- calendar: everything Halcyon's calendar shows (linked calendars, timed notes, birthdays, holidays) appears in the bar's calendar
    readonly property int maxSpanDays: 14

    function occurrences(events) {
        const out = [];
        events.forEach((e) => {
            const ms = e.start > 1e11 ? e.start : e.start * 1000;
            const endMs = e.end > 1e11 ? e.end : e.end * 1000;
            const first = new Date(ms);
            // an all-day event ends on the day after its last, so it spans whole days
            const days = e.allDay ? Math.max(1, Math.min(root.maxSpanDays, Math.round((endMs - ms) / 86400000))) : 1;
            for (let i = 0; i < days; i++) {
                const d = new Date(first.getFullYear(), first.getMonth(), first.getDate() + i, first.getHours(), first.getMinutes());
                out.push({
                    "id": "halcyon:" + e.id + "@" + i,
                    "name": e.title || "",
                    "year": d.getFullYear(),
                    "month": d.getMonth(),
                    "day": d.getDate(),
                    "hour": e.allDay ? 0 : d.getHours(),
                    "minute": e.allDay ? 0 : d.getMinutes(),
                    "allDay": !!e.allDay,
                    "repeat": "",
                    "feed": "halcyon",
                    "cal": "Halcyon"
                });
            }
        });
        return out;
    }

    FileView {
        path: Quickshell.env("HOME") + "/.local/state/island/calendar/events.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { Agenda.extra = root.occurrences(JSON.parse(text()).events || []); } catch (e) { }
        }
    }
}
