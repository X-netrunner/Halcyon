import QtQuick

// Everything optional about the launcher, behind its one gear: Icon size, Recent apps, Apps on open, Clear history.
// It floats over the launcher's top right corner. The owner (Launcher.qml) saves the choices through opt (shell.qml setOpt).
Item {
    id: g
    property var pal
    property string iconSize: "m"
    property bool recents: true
    property bool browse: true
    property bool showBrowse: true               // not in the Glass search: it always starts as only the search box
    property bool armClear: false
    property real topInset: 0                    // where the panel starts (just under the search box)
    readonly property real panelH: card.height
    signal changed(string key, var value)       // "launcherView" "launcherIcons" "launcherRecents" "launcherCats" "launcherBrowse"
    signal clearRequested()
    signal dismissed()

    readonly property int rowH: 40
    readonly property int panelW: 264
    readonly property var sizes: [{ k: "s", t: "Small" }, { k: "m", t: "Medium" }, { k: "l", t: "Large" }]

    MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; onPressed: g.dismissed() }

    Glass {
        id: card
        pal: g.pal
        shadow: true
        opacityBody: g.pal.glassSolid
        radius: g.pal.rMd
        anchors { right: parent.right; top: parent.top; rightMargin: g.pal.s1; topMargin: g.topInset }
        width: g.panelW
        height: col.implicitHeight + 2 * g.pal.s3
        transform: GrowFrom { pal: g.pal; shown: g.visible; ox: card.width; oy: 0 }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: m => { m.accepted = true } }

        Column {
            id: col
            x: g.pal.s3; y: g.pal.s3
            width: card.width - 2 * g.pal.s3
            spacing: 0

            // the drop-down unfolds inside its row, so the rows under it move down while it is open
            Item {
                width: col.width; height: Math.max(g.rowH, sizeDrop.implicitHeight + g.pal.s2)
                LText { pal: g.pal; text: "Icon size"; y: Math.round((g.rowH - height) / 2) }
                SDrop {
                    id: sizeDrop
                    pal: g.pal
                    x: col.width - width
                    y: Math.round((g.rowH - 36) / 2)
                    width: 120
                    summary: { for (var i = 0; i < g.sizes.length; i++) if (g.sizes[i].k === g.iconSize) return g.sizes[i].t; return "Medium" }
                    items: g.sizes.map(function (s) { return { t: s.t, on: s.k === g.iconSize } })
                    onPicked: i => g.changed("launcherIcons", g.sizes[i].k)
                }
            }
            Item {
                width: col.width; height: g.rowH
                LText { pal: g.pal; text: "Recent apps"; anchors.verticalCenter: parent.verticalCenter }
                Toggle {
                    pal: g.pal
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    on: g.recents
                    onToggled: g.changed("launcherRecents", !g.recents)
                }
            }
            Item {
                visible: g.showBrowse
                width: col.width; height: g.showBrowse ? g.rowH : 0
                LText { id: boLbl; pal: g.pal; text: "Apps on open"; anchors.verticalCenter: parent.verticalCenter }
                Toggle {
                    id: boTog
                    pal: g.pal
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    on: g.browse
                    onToggled: g.changed("launcherBrowse", !g.browse)
                }
                // off = only the search box until you type
                MouseArea { id: boHint; anchors.fill: boLbl; hoverEnabled: true }
                Tip { pal: g.pal; target: boLbl; shown: boHint.containsMouse; text: "Off: only the search box until you type" }
            }
            Item {
                width: col.width; height: g.rowH
                z: g.armClear ? 10 : 0
                StageDim { pal: g.pal; shown: g.armClear; corner: 10 }
                LText { pal: g.pal; text: "History"; anchors.verticalCenter: parent.verticalCenter }
                Chip {
                    pal: g.pal
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    implicitHeight: 28
                    padX: g.pal.s3
                    danger: g.armClear
                    label: g.armClear ? "Sure?" : "Clear"
                    onClicked: { if (g.armClear) { g.armClear = false; g.clearRequested() } else g.armClear = true }
                }
            }
        }
    }
    onVisibleChanged: if (!visible) armClear = false
}
