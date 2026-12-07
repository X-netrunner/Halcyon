import QtQuick
import "BarLayout.js" as BL

// Part of the bar builder window (BarBuilderWindow.qml). `bb` is that window.
// One element drawn the way the real bar draws it (the window's mock components, sample data). `wid` is a catalog id or an instance key;
// `stretch` is the extra length (px, both ends together) a visualizer is given: it fills it with more bars, as on the real bar;
// `flat` keeps it lying flat even on a left / right bar (the ready row's icons are always drawn flat).
Item {
    required property var bb
    id: mw
    property string wid: ""
    property real stretch: 0
    property bool flat: false
    readonly property bool turn: bb.vert && !flat
    width: ld.item ? ld.item.implicitWidth : 0
    height: ld.item ? ld.item.height : bb.barH
    Loader {
        id: ld
        sourceComponent: bb.open ? bb.mockFor(BL.baseOf(mw.wid)) : null
        onLoaded: {
            if (!item) return
            if (item.stretch !== undefined) item.stretch = Qt.binding(function () { return mw.stretch })
            if (item.turned !== undefined) item.turned = Qt.binding(function () { return mw.turn })
        }
    }
}
