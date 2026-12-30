import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Settings custom leaf "notifBuilder" (moved out of Settings.qml). `root` is the Settings scope.
NotifBuilder {
    Pending { id: pend }
    UndoBar { Layout.fillWidth: true; pal: root.pal; pending: pend }
    property var root                  // the Settings scope (it hands itself in)
    pal: root.pal
    layout: root.get("opt:notifLayout")
    onOpenRequested: root.nbOpen = true
    onResetRequested: {
        pend.flush()
        var old = root.get("opt:notifLayout")
        root.setting("opt:notifLayout", null)
        pend.ask("notif", "Box reset", function () {}, function () { root.setting("opt:notifLayout", old === undefined ? null : old) })
    }
}
