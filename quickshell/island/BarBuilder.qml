import QtQuick
import QtQuick.Layouts
import "BarLayout.js" as BL

// Settings > Bar, last row: a small picture of the bar as it is now, the button that opens the builder window (BarBuilderWindow.qml,
// where elements are dragged into place and the padding is typed) and Reset. Shape, edge, rail look, capsules, special workspaces and
// the Performance tab look are ordinary rows of Settings > Bar now (drop-down menus; the `bl:` keys of Settings.qml), so nothing
// is set twice. The picture follows every change at once.
ColumnLayout {
    Pending { id: pend }
    UndoBar { Layout.fillWidth: true; pal: bb.pal; pending: pend }
    function resetLayout() {
        pend.flush()
        var old = layout
        edited(BL.defaults())
        pend.ask("bar", "Layout reset", function () {}, function () { bb.edited(old) })
    }
    id: bb
    property var pal
    property var layout: null                  // opt.barLayout (anything: it is cleaned up here)
    property string barStyle: "island"        // opt.barStyle: only Rail and Custom bars have a layout to edit
    signal edited(var layout)
    signal openRequested()

    readonly property bool editable: barStyle === "rail" || barStyle === "custom"
    readonly property var cur: BL.normalize(layout)
    // on a Left / Right bar the three places run from the top of the screen to the bottom
    readonly property var zoneInfo: [
        { k: "left", t: BL.zoneTitle(cur, "left") },
        { k: "center", t: BL.zoneTitle(cur, "center") },
        { k: "right", t: BL.zoneTitle(cur, "right") }
    ]

    width: parent ? parent.width : 0
    spacing: 12

    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        visible: !bb.editable
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: "The " + bb.barStyle + " bar has no layout. Use Rail or Custom."
        color: bb.pal.muted
        font.family: bb.pal.uiFont
        font.pixelSize: 12
    }

    // a small picture of the bar as it is now
    Rectangle {
        id: preview
        visible: bb.editable
        Layout.fillWidth: true
        implicitHeight: pvRow.implicitHeight + 20
        radius: bb.cur.shape === "island" ? implicitHeight / 2 : 14
        color: Qt.alpha(bb.pal.bg, 0.55)
        border.width: 1
        border.color: Qt.alpha(bb.pal.accent, 0.25)
        RowLayout {
            id: pvRow
            anchors.fill: parent
            anchors.margins: 10
            spacing: 8
            Repeater {
                model: bb.zoneInfo
                delegate: Flow {
                    id: pvZone
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 4
                    layoutDirection: modelData.k === "right" ? Qt.RightToLeft : Qt.LeftToRight
                    Repeater {
                        model: bb.cur[pvZone.modelData.k]
                        delegate: Rectangle {
                            required property string modelData
                            width: pvT.implicitWidth + 12
                            height: 20
                            radius: preview.radius - pvRow.anchors.margins
                            color: Qt.alpha(bb.pal.accent, 0.20)
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                id: pvT
                                anchors.centerIn: parent
                                text: BL.shortOf(parent.modelData)
                                color: bb.pal.text
                                font.family: bb.pal.uiFont
                                font.pixelSize: 12
                            }
                        }
                    }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        visible: bb.cur[pvZone.modelData.k].length === 0
                        text: "empty"
                        color: bb.pal.muted
                        font.family: bb.pal.uiFont
                        font.pixelSize: 12
                        font.italic: true
                    }
                }
            }
        }
    }

    ActionRow {
        visible: bb.editable
        Layout.fillWidth: true
        gap: 12
        pal: bb.pal
        controls: [
            ActionChip { pal: bb.pal; label: "Open the bar builder"; on: true; onClicked: bb.openRequested() },
            ActionChip { pal: bb.pal; label: "Reset to the default layout"; doneLabel: "Reset"; onClicked: bb.resetLayout() }
        ]
    }
}
