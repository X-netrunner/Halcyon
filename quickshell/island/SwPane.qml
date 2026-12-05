import QtQuick

// Part of StartupWindow.qml. Its own file, not an inline component: inline components of that window fail to resolve on some Qt builds
// ("SwPane is not a type"). The palette (and the "still" flag, Settings > Motion reduced) come from the window.
// one tab's content: the panes cross-fade. `current` is the window's active tab.
Item {
    id: pane
    property var pal
    property bool still: false
    property string current: ""
    property string tabId: ""
    anchors.fill: parent
    opacity: pane.current === pane.tabId ? 1 : 0
    visible: opacity > 0.01
    enabled: pane.current === pane.tabId
    Behavior on opacity { enabled: !pane.still; SwNum { pal: pane.pal; fast: true } }
}
