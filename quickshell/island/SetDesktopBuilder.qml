import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "DeskSpots.js" as DS

// Settings custom leaf "desktopBuilder" (moved out of Settings.qml). `root` is the Settings scope.
DesktopBuilder {
    Pending { id: pend }
    UndoBar { Layout.fillWidth: true; pal: root.pal; pending: pend }
    property var root                  // the Settings scope (it hands itself in)
    pal: root.pal
    opt: root.opt
    onOpenRequested: t => root.openDesktopBuilder(t)
    function keep(keys) { return keys.map(function (k) { return [k, root.get("opt:" + k)] }).filter(function (e) { return e[1] !== undefined }) }
    function restore(old) { for (var i = 0; i < old.length; i++) root.setting("opt:" + old[i][0], old[i][1]) }
    onResetRequested: {
        pend.flush()
        var old = keep(Object.keys(DS.resetValues).concat(["boxSpots", "boxZone"]))
        for (var k in DS.resetValues) root.setting("opt:" + k, DS.resetValues[k])      // the same list the builder window resets
        root.setting("opt:boxSpots", null)
        root.setting("opt:boxZone", null)
        pend.ask("desk", "Desktop reset", function () {}, function () { restore(old) })
    }
}
