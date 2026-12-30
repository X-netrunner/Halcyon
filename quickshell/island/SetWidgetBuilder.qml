import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "WidgetData.js" as WD

// Settings custom leaf "widgetBuilder" (moved out of Settings.qml). `root` is the Settings scope.
// The page has a Desktop / Lock screen switch; `t` below is the one it is on, and each button works on that screen's list of widgets.
WidgetBuilder {
    Pending { id: pend }
    UndoBar { Layout.fillWidth: true; pal: root.pal; pending: pend }
    property var root                  // the Settings scope (it hands itself in)
    pal: root.pal
    opt: root.opt
    onOpenRequested: t => root.openWidgetBuilder("", t)
    onPlaceRequested: t => root.editOnDesktop(t)
    onClearRequested: t => {
        pend.flush()
        var k = "opt:" + WD.keyOf(t), old = root.get(k)
        root.setting(k, null)
        pend.ask(k, "Widgets removed", function () {}, function () { root.setting(k, old === undefined ? null : old) })
    }
}
