import QtQuick
import QtQuick.Layouts

// The window beside the Version Center: opens when the middle card is clicked. Every earlier commit of that repository (30 at a time)
// and every tag, with an Install button on each, and the card's own actions (Update, Roll back, Pin, Restore copy) at the top.
Rectangle {
    id: opts
    property var vc
    property var comp
    signal closed()
    property int tab: 0                      // 0 commits, 1 tags
    readonly property bool greyed: !!comp && (comp.state === "not-chosen" || comp.state === "missing")
    readonly property bool pacman: !!comp && comp.state === "pacman"
    readonly property bool own: !!comp && !greyed && !pacman
    readonly property var lst: comp ? (vc.lists[comp.id] || null) : null
    readonly property bool blocked: vc.locked || vc.planBusy
    readonly property bool behind: !!comp && comp.state === "behind"
    radius: vc.pal.rLg
    color: Qt.alpha(vc.pal.surface, 1)
    border.width: 1
    border.color: vc.pal.line
    MouseArea { anchors.fill: parent; onPressed: m => { m.accepted = true } }

    // read the history when the window is shown and whenever another card comes to the middle
    function load() { if (visible && comp && !greyed && !pacman) vc.showList(comp.id) }
    onVisibleChanged: load()
    onCompChanged: { tab = 0; load() }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text { Layout.fillWidth: true; text: opts.comp ? opts.comp.name : ""; elide: Text.ElideRight; color: opts.vc.pal.text; font.family: opts.vc.pal.uiFont; font.pixelSize: opts.vc.pal.tTitle; font.weight: Font.Medium; renderType: Text.QtRendering }
                Text { Layout.fillWidth: true; text: opts.comp && opts.comp.repo ? opts.comp.repo.slug : "History"; elide: Text.ElideRight; color: opts.vc.pal.muted; font.family: opts.vc.pal.mono; font.pixelSize: opts.vc.pal.tCap; renderType: Text.QtRendering }
            }
            VersionBtn { pal: opts.vc.pal; label: "Close"; Layout.alignment: Qt.AlignTop; onClicked: opts.closed() }
        }

        // what can be done to this one
        Flow {
            visible: opts.own
            Layout.fillWidth: true
            spacing: 8
            VersionBtn {
                pal: opts.vc.pal
                label: opts.behind ? "Update" : "Up to date"
                disabled: opts.blocked || !(opts.comp && (opts.comp.state === "behind" || opts.comp.state === "unreg"))
                onClicked: opts.vc.askUpdate(opts.comp.id)
            }
            VersionBtn {
                pal: opts.vc.pal
                label: "Roll back"
                disabled: opts.blocked || !(opts.comp && opts.comp.previous)
                onClicked: opts.vc.askRollback(opts.comp.id)
            }
            VersionBtn {
                pal: opts.vc.pal
                label: opts.comp && opts.comp.pinned ? "Unpin" : "Pin"
                disabled: opts.blocked || !(opts.comp && (opts.comp.pinned || (opts.comp.installed && opts.comp.installed.sha)))
                onClicked: opts.vc.pinToggle(opts.comp.id)
            }
            VersionBtn {
                pal: opts.vc.pal
                label: "Put copy back"
                disabled: opts.blocked
                onClicked: opts.vc.askRestore(opts.comp.id)
            }
        }
        VersionBtn {
            visible: opts.greyed
            pal: opts.vc.pal
            label: "Install"
            disabled: opts.vc.locked
            onClicked: opts.vc.askInstallNew(opts.comp.id)
        }
        Text {
            Layout.fillWidth: true
            visible: opts.pacman
            text: "Managed by pacman."
            wrapMode: Text.WordWrap; color: opts.vc.pal.muted; font.family: opts.vc.pal.uiFont; font.pixelSize: opts.vc.pal.tBody; renderType: Text.QtRendering
        }

        // the two lists
        RowLayout {
            visible: opts.own
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: [ "Commits", "Tags" ]
                delegate: Rectangle {
                    id: tb
                    required property string modelData
                    required property int index
                    readonly property bool on: opts.tab === index
                    implicitHeight: 30
                    implicitWidth: tbTxt.implicitWidth + 26
                    radius: 10
                    color: on ? Qt.alpha(opts.vc.pal.accent, 0.20) : (tbMa.containsMouse ? opts.vc.pal.fillHover : opts.vc.pal.fill)
                    border.width: 1
                    border.color: on ? Qt.alpha(opts.vc.pal.accent, 0.45) : opts.vc.pal.lineSoft
                    Behavior on color { ColorAnimation { duration: opts.vc.pal.dFast } }
                    Text {
                        id: tbTxt
                        anchors.centerIn: parent
                        text: tb.modelData + (tb.index === 1 && opts.lst && opts.lst.tags.length > 0 ? "  " + opts.lst.tags.length : "")
                        color: tb.on ? opts.vc.pal.text : opts.vc.pal.muted
                        font.family: opts.vc.pal.uiFont
                        font.pixelSize: opts.vc.pal.tBody - 1
                        renderType: Text.QtRendering
                    }
                    MouseArea { id: tbMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: opts.tab = tb.index }
                }
            }
            Item { Layout.fillWidth: true }
        }

        Flickable {
            id: fl
            visible: opts.own
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: opts.tab === 0 ? commitsCol.height : tagsCol.height
            boundsBehavior: Flickable.StopAtBounds

            VersionCommits {
                id: commitsCol
                visible: opts.tab === 0 && !!(opts.lst && opts.lst.open)
                width: fl.width
                vc: opts.vc
                comp: opts.comp
                lst: opts.lst
                tagsOn: false
            }
            ColumnLayout {
                id: tagsCol
                visible: opts.tab === 1
                width: fl.width
                spacing: 4
                Repeater {
                    model: opts.lst ? opts.lst.tags : []
                    delegate: Rectangle {
                        id: tr
                        required property var modelData
                        required property int index
                        readonly property bool installed: !!(opts.comp && opts.comp.installed && opts.comp.installed.sha === modelData.sha)
                        Layout.fillWidth: true
                        implicitHeight: 38
                        radius: opts.vc.pal.rSm
                        color: trHv.hovered ? opts.vc.pal.fillHover : (installed ? Qt.alpha(opts.vc.pal.accent, 0.12) : "transparent")
                        Behavior on color { ColorAnimation { duration: opts.vc.pal.dFast } }
                        HoverHandler { id: trHv }
                        RowLayout {
                            anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
                            spacing: 12
                            Text { Layout.fillWidth: true; text: tr.modelData.tag; elide: Text.ElideRight; color: opts.vc.pal.text; font.family: opts.vc.pal.mono; font.pixelSize: opts.vc.pal.tBody - 1; renderType: Text.QtRendering }
                            VersionText { pal: opts.vc.pal; kind: "mono"; text: String(tr.modelData.sha).substring(0, 7); color: opts.vc.pal.accent }
                            VersionText { pal: opts.vc.pal; kind: "small"; visible: true; opacity: trHv.hovered && !tr.installed ? 0 : 1; text: opts.vc.fmtDate(tr.modelData.date); Layout.preferredWidth: 84; horizontalAlignment: Text.AlignRight }
                            VersionBadge { pal: opts.vc.pal; visible: tr.installed; label: "installed"; tone: opts.vc.pal.good }
                            VersionBtn {
                                pal: opts.vc.pal
                                visible: !tr.installed
                                opacity: trHv.hovered ? 1 : 0
                                label: "Install"
                                implicitHeight: 26
                                disabled: opts.vc.locked || opts.vc.planBusy
                                onClicked: opts.vc.ask("install", opts.comp.id, tr.modelData.sha, tr.modelData.tag)
                            }
                        }
                    }
                }
                VersionText { pal: opts.vc.pal; kind: "small"; visible: !!(opts.lst && opts.lst.tags.length === 0); text: opts.lst && opts.lst.loading ? "Looking for tags…" : "This repository has no tags yet." }
            }
        }
        Item { visible: !opts.own; Layout.fillHeight: true }
    }
}
