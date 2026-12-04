import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
import "NotifOpen.js" as NO

// One app in the "Constellation" look: a star on a dashed rail, the app's name and its newest notification next to it.
// An app with several notifications shows a small count and folds open (click) to list all of them on one soft, rounded surface.
//   click, one notification    run its default action (if any) and remove it
//   click, several             fold open / closed
//   ✕                          remove it (the whole app when folded)
// No card around the closed rows: the rail and the star are the structure, so nothing is ever cut by a straight edge.
Item {
    id: f
    property var pal
    property string app: ""
    property var items: []                  // Notification objects, newest first
    property var arrivedMap: ({})
    property real now: 0
    property bool open: false
    property bool first: false
    property bool last: false
    signal toggled()
    signal dismissItem(var n)
    signal dismissAll()

    readonly property bool multi: items.length > 1
    readonly property bool expanded: multi && open
    readonly property var lead: items.length > 0 ? items[0] : null
    readonly property bool critical: {
        for (var i = 0; i < items.length; i++)
            if (items[i].urgency === NotificationUrgency.Critical) return true
        return false
    }
    readonly property color tone: critical ? pal.bad : pal.accent
    readonly property real nodeX: 22
    readonly property real nodeY: 11

    function rel(id) {
        var t = arrivedMap[id] || 0
        if (t <= 0) return ""
        var s = Math.max(0, Math.floor((now - t) / 1000))
        if (s < 45) return "now"
        if (s < 3600) return Math.max(1, Math.round(s / 60)) + "m"
        if (s < 86400) return Math.round(s / 3600) + "h"
        return Qt.formatDateTime(new Date(t), "d MMM")
    }
    function extraOf(n) {
        var out = []
        var a = n ? n.actions : []
        if (a) for (var i = 0; i < a.length; i++) if (a[i].identifier !== "default") out.push(a[i])
        return out
    }
    function runDefault(n) {
        if (!n) return
        var p = NO.plan(n, Quickshell.env("HOME"))
        if (p.def) p.def.invoke()
        Quickshell.execDetached(p.cmd)
    }

    height: head.height + (expanded ? subBox.height + 6 : 0) + 6
    Behavior on height { enabled: f.pal.motion > 0.05; NumberAnimation { duration: f.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: f.pal.curveDecel } }

    // the rail: runs through the whole row and on into the next one; it starts at the first star and ends at the last
    DashRail {
        visible: !(f.first && f.last)
        x: f.nodeX - 1
        y: f.first ? f.nodeY + 6 : 0
        height: Math.max(0, (f.last ? f.nodeY - 6 : f.height) - y)
        color: Qt.alpha(f.pal.text, 0.16)
    }
    StarNode {
        x: f.nodeX - size / 2
        y: f.nodeY - size / 2
        size: 15
        tone: f.tone
        shine: hh.hovered || f.expanded ? 1 : 0.62
        Behavior on shine { NumberAnimation { duration: f.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
    }

    // ------------------------------------------------------------ the row (always shown)
    Item {
        id: head
        x: 0; y: 0
        width: f.width
        height: headCol.implicitHeight + 8

        HoverHandler { id: hh }
        MouseArea { anchors.fill: parent; onClicked: { if (f.multi) f.toggled(); else f.runDefault(f.lead) } }

        ColumnLayout {
            id: headCol
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 46; rightMargin: 8 }
            spacing: 1

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 22
                spacing: 6
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    Layout.fillWidth: true
                    text: f.app
                    color: f.tone
                    font.family: f.pal.uiFont
                    font.pixelSize: f.pal.tCap
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    visible: !f.expanded && text !== ""
                    text: f.lead ? f.rel(f.lead.id) : ""
                    color: Qt.alpha(f.pal.muted, 0.9)
                    font.family: f.pal.uiFont
                    font.pixelSize: f.pal.tCap
                }
                // how many, only when there is more than one: a small round capsule with the number
                Rectangle {
                    visible: f.multi
                    implicitHeight: 18
                    implicitWidth: Math.max(18, cnt.implicitWidth + 10)
                    radius: 9
                    color: Qt.alpha(f.tone, 0.16)
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        id: cnt
                        anchors.centerIn: parent
                        text: f.items.length
                        color: f.tone
                        font.family: f.pal.uiFont
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }
                }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    visible: f.multi
                    text: String.fromCodePoint(0xF0140)
                    color: f.pal.muted
                    font.family: f.pal.font
                    font.pixelSize: 15
                    rotation: f.expanded ? 180 : 0
                    Behavior on rotation { NumberAnimation { duration: f.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: f.pal.curve } }
                }
                Rectangle {
                    implicitWidth: 20; implicitHeight: 20; radius: 10
                    color: xHead.containsMouse ? Qt.alpha(f.pal.text, 0.12) : "transparent"
                    opacity: hh.hovered ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: f.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; text: "✕"; color: xHead.containsMouse ? f.pal.text : f.pal.muted; font.pixelSize: 10 }
                    MouseArea { id: xHead; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { if (f.multi) f.dismissAll(); else f.dismissItem(f.lead) } }
                }
            }
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                Layout.fillWidth: true
                visible: !f.expanded && text !== ""
                text: f.lead ? f.lead.summary : ""
                color: f.pal.text
                font.family: f.pal.uiFont
                font.pixelSize: f.pal.tBody + 1
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                Layout.fillWidth: true
                visible: !f.expanded && text !== ""
                text: f.lead && f.lead.body ? f.lead.body.replace(/\n/g, " ") : ""
                textFormat: Text.StyledText
                color: Qt.alpha(f.pal.text, 0.66)
                font.family: f.pal.uiFont
                font.pixelSize: f.pal.tBody
                elide: Text.ElideRight
            }
            // a lone notification's own buttons (Reply ...) sit right under it
            RowLayout {
                visible: !f.multi && f.extraOf(f.lead).length > 0
                Layout.topMargin: 6
                spacing: 6
                Repeater {
                    model: f.extraOf(f.lead)
                    delegate: Chip {
                        required property var modelData
                        pal: f.pal
                        label: modelData.text
                        maxLabel: 120
                        Layout.preferredHeight: 30
                        onClicked: { var n = f.lead; modelData.invoke(); if (typeof f !== "undefined" && f) f.dismissItem(n) }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------ folded open: all of the app's notifications on one rounded surface
    Rectangle {
        id: subBox
        x: 46
        y: head.height + 2
        width: f.width - 46 - 8
        height: subCol.implicitHeight + 12
        radius: f.pal.rMd
        color: Qt.alpha(f.pal.surface, 0.6)
        opacity: f.expanded ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: f.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }

        ColumnLayout {
            id: subCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
            spacing: 0
            Repeater {
                model: f.items
                delegate: Item {
                    id: it
                    required property int index
                    required property var modelData
                    readonly property var n: modelData
                    Layout.fillWidth: true
                    implicitHeight: itc.implicitHeight + 20

                    Rectangle {
                        anchors.fill: parent
                        anchors.topMargin: 1; anchors.bottomMargin: 1
                        radius: f.pal.rSm
                        color: Qt.alpha(f.pal.surfaceHi, ihov.hovered ? 0.55 : 0)
                        Behavior on color { ColorAnimation { duration: f.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                    }
                    // a short, round-ended divider between notifications (not at the first one)
                    Rectangle { visible: it.index > 0; x: 14; width: parent.width - 28; y: 0; height: 1; radius: 0.5; color: f.pal.lineSoft }
                    HoverHandler { id: ihov }
                    MouseArea { anchors.fill: parent; onClicked: f.runDefault(it.n) }

                    ColumnLayout {
                        id: itc
                        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 10; rightMargin: 10; topMargin: 10 }
                        spacing: 2
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                Layout.fillWidth: true
                                text: it.n ? it.n.summary : ""
                                color: f.pal.text
                                font.family: f.pal.uiFont
                                font.pixelSize: f.pal.tBody + 1
                                font.weight: Font.Medium
                                wrapMode: Text.Wrap
                            }
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                text: f.rel(it.n ? it.n.id : 0)
                                color: Qt.alpha(f.pal.muted, 0.9)
                                font.family: f.pal.uiFont
                                font.pixelSize: f.pal.tCap
                                opacity: ihov.hovered ? 0 : 1
                                Behavior on opacity { NumberAnimation { duration: f.pal.dFast } }
                            }
                        }
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            Layout.fillWidth: true
                            visible: text !== ""
                            text: it.n && it.n.body ? it.n.body.replace(/\n/g, "<br>") : ""
                            textFormat: Text.StyledText
                            color: Qt.alpha(f.pal.text, 0.7)
                            font.family: f.pal.uiFont
                            font.pixelSize: f.pal.tBody
                            lineHeight: 1.1
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                        }
                        RowLayout {
                            visible: f.extraOf(it.n).length > 0
                            Layout.topMargin: 6
                            spacing: 6
                            Repeater {
                                model: f.extraOf(it.n)
                                delegate: Chip {
                                    required property var modelData
                                    pal: f.pal
                                    label: modelData.text
                                    maxLabel: 120
                                    Layout.preferredHeight: 30
                                    onClicked: { var n = it.n; modelData.invoke(); if (typeof f !== "undefined" && f) f.dismissItem(n) }
                                }
                            }
                        }
                    }
                    // the ✕ takes the time's place while hovering
                    Rectangle {
                        anchors { right: parent.right; top: parent.top; rightMargin: 8; topMargin: 8 }
                        implicitWidth: 20; implicitHeight: 20; radius: 10
                        color: xIt.containsMouse ? Qt.alpha(f.pal.text, 0.12) : "transparent"
                        opacity: ihov.hovered ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: f.pal.dFast } }
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; text: "✕"; color: xIt.containsMouse ? f.pal.text : f.pal.muted; font.pixelSize: 10 }
                        MouseArea { id: xIt; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: f.dismissItem(it.n) }
                    }
                }
            }
        }
    }
}
