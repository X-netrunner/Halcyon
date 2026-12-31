import QtQuick
import QtQuick.Layouts

// The commit list of one Version Center card (loaded on demand by VersionCenter).
ColumnLayout {
    property var vc
    id: card
    property var comp
    property var lst
    property bool tagsOn: true               // the tag chips at the top (the history window has its own Tags tab)
    visible: !!(card.lst && card.lst.open)
    Layout.fillWidth: true
    spacing: 4
    // the list fades up each time it is opened
    opacity: visible ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: vc.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: vc.pal.curveFx } }
    Flow {
        visible: card.tagsOn && !!(card.lst && card.lst.tags.length > 0)
        Layout.fillWidth: true
        spacing: 8
        VersionText { pal: vc.pal; kind: "label"; text: "Tags"; height: 24; verticalAlignment: Text.AlignVCenter }
        Repeater {
            model: card.lst ? card.lst.tags : []
            delegate: Rectangle {
                id: tg
                required property var modelData
                required property int index
                implicitWidth: tgTxt.implicitWidth + 18
                implicitHeight: 24
                radius: 8
                color: tgMa.containsMouse ? vc.pal.fillHover : vc.pal.fill
                Behavior on color { ColorAnimation { duration: vc.pal.dFast } }
                property real appear: 0
                Component.onCompleted: tgA.start()
                SequentialAnimation { id: tgA
                    PauseAnimation { duration: vc.pal.motion > 0.05 ? Math.min(tg.index, 8) * 35 : 0 }
                    NumberAnimation { target: tg; property: "appear"; to: 1; duration: vc.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: vc.pal.curveSoft }
                }
                opacity: Math.min(1, appear * 1.5)
                scale: 0.85 + 0.15 * appear
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; id: tgTxt; anchors.centerIn: parent; text: modelData.tag; color: vc.pal.text; font.family: vc.pal.mono; font.pixelSize: vc.pal.tCap }
                BusySweep { pal: vc.pal; active: vc.installingRef === tg.modelData.tag; outerRadius: tg.radius }
                PressTint { pal: vc.pal; area: tgMa; hover: false }
                MouseArea { id: tgMa; anchors.fill: parent; anchors.topMargin: -4; anchors.bottomMargin: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: !vc.locked && !vc.planBusy; onClicked: vc.ask("install", card.comp.id, modelData.tag, modelData.tag) }
            }
        }
    }
    VersionText { pal: vc.pal; kind: "small"; visible: !!(card.lst && card.lst.offline); text: "You are offline, so this is the list saved last time." }
    SkeletonRows { pal: vc.pal; loading: !!(card.lst && card.lst.loading && card.lst.commits.length === 0); Layout.fillWidth: true }
    Repeater {
        model: card.lst ? card.lst.commits : []
        delegate: Rectangle {
            id: cr
            required property var modelData
            required property int index
            Layout.fillWidth: true
            implicitHeight: 34
            radius: vc.pal.rSm
            // rows slide in one after another (only the first dozen are staggered, so 'Load 30 more' does not crawl)
            property real appear: 0
            Component.onCompleted: crA.start()
            SequentialAnimation { id: crA
                PauseAnimation { duration: vc.pal.motion > 0.05 ? (cr.index % 30 < 12 ? (cr.index % 30) * 28 : 0) : 0 }
                NumberAnimation { target: cr; property: "appear"; to: 1; duration: vc.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: vc.pal.curveDecel }
            }
            opacity: appear
            transform: Translate { x: (1 - cr.appear) * 18 }
            color: crHv.hovered ? vc.pal.fillHover : (modelData.rel === "installed" ? Qt.alpha(vc.pal.accent, 0.12) : "transparent")
            Behavior on color { ColorAnimation { duration: vc.pal.dFast } }
            HoverHandler { id: crHv }
            RowLayout {
                anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
                spacing: 12
                VersionText { pal: vc.pal; kind: "mono"; text: cr.modelData.short; color: vc.pal.accent; Layout.preferredWidth: 64 }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    Layout.fillWidth: true
                    text: cr.modelData.subject
                    color: vc.pal.text
                    elide: Text.ElideRight
                    font.family: vc.pal.uiFont
                    font.pixelSize: vc.pal.tBody - 1
                }
                VersionBadge { pal: vc.pal; visible: cr.modelData.tags.length > 0; label: cr.modelData.tags.length > 0 ? cr.modelData.tags[0] : ""; tone: vc.pal.muted }
                VersionBadge { pal: vc.pal; visible: cr.modelData.rel === "installed"; label: "installed"; tone: vc.pal.good }
                VersionText { pal: vc.pal; kind: "small"; visible: cr.width > 470 && !crHv.hovered; text: vc.fmtDate(cr.modelData.date); Layout.preferredWidth: 84; horizontalAlignment: Text.AlignRight }
                Item {
                    visible: cr.modelData.rel !== "installed"
                    implicitWidth: ib.implicitWidth
                    implicitHeight: 26
                    opacity: crHv.hovered || ib.busy ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: vc.pal.dFast } }
                    VersionBtn { id: ib; pal: vc.pal
                        label: "Install"
                        implicitHeight: 26
                        busy: vc.installingRef === cr.modelData.sha
                        disabled: vc.locked || vc.planBusy
                        onClicked: vc.ask("install", card.comp.id, cr.modelData.sha, cr.modelData.short)
                    }
                }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        visible: !!(card.lst && (card.lst.more || card.lst.loading))
        VersionBtn { pal: vc.pal; label: card.lst && card.lst.loading ? "Loading…" : "Load 30 more"; busy: !!(card.lst && card.lst.loading); disabled: !!(card.lst && card.lst.loading); onClicked: vc.loadLog(card.comp.id, card.lst.commits.length) }
    }
    VersionText { pal: vc.pal; kind: "small"; visible: !!(card.lst && !card.lst.loading && card.lst.commits.length === 0); text: "No history yet. Check now will bring it in." }
}
