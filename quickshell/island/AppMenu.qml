import QtQuick

// The app's tiny menu (right click, long press, Ctrl + K, Alt + Enter): Open, Pin / Unpin, Open new window, Hide, Uninstall and "More".
// It is a plain, still card (no jelly, no shadow layer, no animation: it is just there) that opens below the tile, or above it when
// there is no room, and keeps that side while its rows load. The keyboard stays in the search box: Launcher.qml moves `sel` and
// calls chosen().
Item {
    id: m
    property var pal
    property var rows: []              // LauncherLogic.menuRows()
    property int sel: 0
    property string armId: ""          // a row that ends something: it says so and waits for a second Enter / click
    property var anchorRect: null      // the tile, in this item's coordinates: { x, y, w, h }
    property bool neutral: true
    signal chosen(int i)
    signal hovered(int i)
    signal dismissed()
    signal held(int i)                      // a confirm row held with the mouse

    readonly property int rowH: 32
    readonly property int menuW: 208
    readonly property int menuH: rows.length * rowH + 2 * pal.s2
    // the side is decided once per opening, for the biggest the menu gets (Open, Pin, new window, Hide, Uninstall, More + its rows land
    // after the first ones), so it never jumps from below to above
    property bool above: false
    function decide() {
        if (!anchorRect) { above = false; return }
        var need = 7 * rowH + 2 * pal.s2
        above = anchorRect.y + anchorRect.h + pal.s1 + need > height && anchorRect.y - need - pal.s1 >= 0
    }
    onAnchorRectChanged: decide()
    onVisibleChanged: if (visible) decide()

    // a click away closes it
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; onPressed: m.dismissed() }

    Glass {
        id: card
        transform: GrowFrom { pal: m.pal; shown: card.visible; ox: m.anchorRect ? m.anchorRect.x + m.anchorRect.w / 2 - card.x : card.width / 2; oy: m.above ? card.height : 0 }
        pal: m.pal
        shadow: false
        jellyOn: false
        opacityBody: m.pal.glassSolid
        radius: m.pal.rMd
        width: m.menuW
        height: m.menuH
        x: Math.round(Math.max(m.pal.s2, Math.min(m.width - width - m.pal.s2, m.anchorRect ? m.anchorRect.x + (m.anchorRect.w - width) / 2 : 0)))
        y: Math.round(!m.anchorRect ? 0
              : m.above ? Math.max(0, m.anchorRect.y - height - m.pal.s1)
              : Math.max(0, Math.min(m.height - height, m.anchorRect.y + m.anchorRect.h + m.pal.s1)))
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: mm => { mm.accepted = true } }

        Column {
            x: m.pal.s2; y: m.pal.s2
            width: card.width - 2 * m.pal.s2
            Repeater {
                model: m.rows
                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool cur: index === m.sel
                    readonly property bool armed: m.armId === modelData.id
                    width: parent.width
                    height: m.rowH
                    Rectangle {
                        anchors.fill: parent
                        radius: card.radius - m.pal.s2
                        color: rowHa.pressed ? Qt.alpha(row.modelData.danger ? m.pal.bad : (m.neutral ? m.pal.text : m.pal.accent), row.modelData.danger ? 0.26 : 0.18)
                             : row.armed ? Qt.alpha(m.pal.bad, 0.22)
                             : row.cur ? Qt.alpha(row.modelData.danger ? m.pal.bad : (m.neutral ? m.pal.text : m.pal.accent), row.modelData.danger ? 0.14 : 0.10)
                             : "transparent"
                        Behavior on color { ColorAnimation { duration: m.pal.dFast } }
                    }
                    LText {
                        pal: m.pal
                        x: m.pal.s3
                        y: Math.round((row.height - height) / 2)
                        width: Math.round(row.width - 2 * m.pal.s3 - (row.modelData.more ? m.pal.s4 : 0))
                        height: Math.round(m.pal.tBody + 3)
                        elide: Text.ElideRight
                        verticalAlignment: Text.AlignVCenter
                        text: row.armed ? "Enter again to " + String(row.modelData.label).toLowerCase() : row.modelData.label
                        color: row.modelData.danger ? m.pal.bad : m.pal.text
                    }
                    LText {
                        visible: row.modelData.more === true
                        pal: m.pal
                        x: Math.round(row.width - width - m.pal.s3)
                        y: Math.round((row.height - height) / 2)
                        text: row.modelData.label === "Less" ? "\u25B4" : "\u25BE"
                        color: m.pal.muted
                    }
                    HoldArea {
                        id: rowHa
                        anchors.fill: parent
                        cursorShape: Qt.ArrowCursor
                        hold: row.modelData.confirm === true
                        barColor: m.pal.bad
                        onPositionChanged: if (m.sel !== row.index) m.hovered(row.index)
                        onTapped: m.chosen(row.index)
                        onConfirmed: m.held(row.index)
                    }
                }
            }
        }
    }
}
