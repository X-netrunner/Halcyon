import QtQuick

// Part of the bar builder window (BarBuilderWindow.qml). `bb` is that window.
// The health check in the side panel: what BarSmart.health() found, each with a button that fixes it (Ctrl+Z takes it back).
Column {
    id: doc
    required property var bb
    spacing: 8

    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering
        visible: doc.bb.issues.length === 0
        width: parent.width; wrapMode: Text.WordWrap
        text: "No problems found. It fits this screen and nothing is shown twice."
        color: doc.bb.pal.accent; font.family: doc.bb.pal.uiFont; font.pixelSize: doc.bb.pal.tBody
    }
    Repeater {
        model: doc.visible ? doc.bb.issues : []
        delegate: Rectangle {
            id: card
            required property var modelData
            width: doc.width
            height: body.implicitHeight + 20
            radius: doc.bb.pal.rSm
            color: Qt.alpha(modelData.level === "bad" ? doc.bb.pal.bad : doc.bb.pal.text, modelData.level === "bad" ? 0.10 : 0.05)
            border.width: 1
            border.color: modelData.level === "tip" ? doc.bb.pal.lineSoft : Qt.alpha(modelData.level === "bad" ? doc.bb.pal.bad : doc.bb.pal.accent, 0.5)
            Column {
                id: body
                x: 12; y: 10
                width: parent.width - 24
                spacing: 6
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; width: parent.width; wrapMode: Text.WordWrap; text: card.modelData.title; color: doc.bb.pal.text; font.family: doc.bb.pal.uiFont; font.pixelSize: doc.bb.pal.tBody; font.weight: Font.Medium }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; width: parent.width; wrapMode: Text.WordWrap; text: card.modelData.detail; color: doc.bb.pal.muted; font.family: doc.bb.pal.uiFont; font.pixelSize: doc.bb.pal.tCap }
                Chip { pal: doc.bb.pal; implicitHeight: 28; label: card.modelData.action; onClicked: doc.bb.apply(card.modelData.layout, card.modelData.title + ": fixed") }
            }
        }
    }
}
