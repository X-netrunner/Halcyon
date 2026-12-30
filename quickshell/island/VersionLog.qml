import QtQuick
import QtQuick.Layouts

// The log of a running or finished operation on one Version Center card.
Rectangle {
    property var vc
    id: card
    property var comp
    property var lst
    property var res
    property bool mine: false
    readonly property bool want: card.mine || card.res !== null
    visible: opacity > 0.01
    opacity: want ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: vc.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: vc.pal.curveFx } }
    transform: Translate { y: (1 - card.opacity) * 8 }
    Layout.fillWidth: true
    implicitHeight: logCol.implicitHeight + 24
    radius: vc.pal.rSm
    color: Qt.alpha(vc.pal.bg, 0.45)
    border.width: 1
    border.color: card.mine ? Qt.alpha(vc.pal.accent, 0.45) : vc.pal.lineSoft
    Behavior on border.color { ColorAnimation { duration: vc.pal.dMed } }
    ColumnLayout {
        id: logCol
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
        spacing: 8
        // a running operation: a short bar slides across a thin track, over and over, until it is done
        Item {
            id: runBar
            visible: card.mine
            Layout.fillWidth: true
            implicitHeight: 3
            clip: true
            Rectangle { anchors.fill: parent; radius: 1.5; color: vc.pal.fillHover }
            Rectangle {
                id: runKnob
                width: runBar.width * 0.28
                height: 3
                radius: 1.5
                color: vc.pal.accent
                x: -width
                SequentialAnimation on x {
                    running: runBar.visible && vc.open && vc.pal.motion > 0.05
                    loops: Animation.Infinite
                    NumberAnimation { from: -runKnob.width; to: runBar.width; duration: Math.round(1200 * Math.max(0.5, vc.pal.motion)); easing.type: Easing.InOutSine }
                }
            }
        }
        RowLayout {
            visible: card.mine
            Layout.fillWidth: true
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: vc.opStep !== "" ? vc.opStep : "Taking care of it…"; color: vc.pal.text; font.family: vc.pal.uiFont; font.pixelSize: vc.pal.tBody - 1; font.weight: Font.Normal; Layout.fillWidth: true; elide: Text.ElideRight }
            VersionBtn { pal: vc.pal; label: "Cancel"; onClicked: vc.cancelOp() }
        }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            visible: card.mine && vc.opLines.length > 0
            Layout.fillWidth: true
            text: vc.lastLines(7)
            color: vc.pal.muted
            font.family: vc.pal.mono
            font.pixelSize: vc.pal.tCap
            elide: Text.ElideRight
            maximumLineCount: 7
            wrapMode: Text.NoWrap
        }
        Text { font.features: ({ "zero": 1 }); font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            visible: !card.mine && card.res !== null
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            lineHeight: 1.2
            text: card.res ? (card.res.skipped ? (vc.cap(card.res.skipped) + ": skipped") : (card.res.ok ? (card.res.changed ? "All done. Now at " + String(card.res.to || "").substring(0, 7) + (card.res.older ? " (an older version)" : "") : "Everything was already in place.") : (card.res.error || "That did not quite finish."))) : ""
            color: card.res && card.res.ok ? vc.pal.good : vc.pal.warn
            font.family: vc.pal.uiFont
            font.pixelSize: vc.pal.tBody - 1
        }
        Text { font.features: ({ "zero": 1 }); font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            visible: !card.mine && card.res !== null && !!card.res.restored
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            lineHeight: 1.2
            text: "Your previous version is safely back, just as it was."
            color: vc.pal.warn
            font.family: vc.pal.uiFont
            font.pixelSize: vc.pal.tBody - 1
        }
        Flow {
            visible: !card.mine && card.res !== null && !!card.res.health
            Layout.fillWidth: true
            spacing: 8
            Repeater {
                model: card.res && card.res.health ? card.res.health.checks : []
                delegate: VersionBadge { pal: vc.pal;
                    required property var modelData
                    label: (modelData.ok ? "ok  " : "worth a look  ") + modelData.name + ": " + modelData.detail
                    tone: modelData.ok ? vc.pal.good : vc.pal.warn
                }
            }
        }
        VersionBtn { pal: vc.pal;
            visible: !card.mine && card.res !== null && !!card.res.backup && card.comp.id === "ai-antivirus"
            label: "Restore the database copy"
            disabled: vc.locked
            onClicked: vc.askRestore("ai-antivirus")
        }
    }
}
