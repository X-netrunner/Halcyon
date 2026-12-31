import QtQuick
import QtQuick.Layouts

// The Wi-Fi / Bluetooth list of the "Bar" look of StatusPop.qml: roomy rows, a big title with one quiet line under it, round glyphs,
// no boxes inside the card. Same properties and signals as DeviceMenu.qml, so StatusPop drives either one the same way.
ColumnLayout {
    id: root
    property var pal
    property string title: ""
    property var items: []
    property bool hasPower: false
    property bool plain: false          // header and rows only: no rescan button
    property bool powered: true
    property bool scanning: false
    property bool loading: false
    property string emptyText: "Nothing found"
    property string footer: ""
    property int maxHeight: 300
    property string askFor: ""
    property var log: []
    property bool logBusy: false
    property string logTitle: ""
    signal logDismissed()
    signal picked(int index)
    signal powerToggled()
    signal rescanClicked()
    signal footerClicked()
    signal passwordSubmitted(string pw)
    signal askCancelled()

    spacing: 14

    readonly property int realCount: {
        var n = 0
        for (var i = 0; i < items.length; i++) if (!items[i].section) n++
        return n
    }
    readonly property string activeTitle: {
        for (var i = 0; i < items.length; i++) if (items[i].active) return String(items[i].title || "")
        return ""
    }
    readonly property bool still: !pal || pal.dFast <= 0

    onAskForChanged: {
        pwIn.text = ""
        if (askFor !== "") Qt.callLater(function () { pwIn.forceActiveFocus() })
    }

    // ---- header: the title, one line of state, a rescan button and the switch
    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Text {
                renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                text: root.title
                color: root.pal.text
                font.family: root.pal.uiFont; font.pixelSize: 20; font.weight: Font.Medium
            }
            Text {
                Layout.fillWidth: true
                renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                elide: Text.ElideRight
                text: root.loading ? "Checking" : (!root.powered ? "Off" : (root.scanning ? "Searching" : (root.activeTitle !== "" ? "Connected to " + root.activeTitle : "Not connected")))
                color: root.pal.muted
                font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody
            }
        }
        Rectangle {
            visible: !root.plain && root.hasPower && root.powered && !root.loading
            implicitWidth: 34; implicitHeight: 34; radius: 17
            color: rsMa.containsMouse && !root.scanning ? root.pal.fillHover : root.pal.fill
            transform: PressShrink { pal: root.pal; area: rsMa; on: !root.scanning; still: root.still }
            Behavior on color { enabled: !root.still; ColorAnimation { duration: root.pal.dFast } }
            Text {
                anchors.centerIn: parent
                renderType: Text.QtRendering
                text: String.fromCodePoint(0xF0450)
                color: root.scanning ? root.pal.accent : root.pal.muted
                font.family: root.pal.font; font.pixelSize: 15
                NumberAnimation on rotation { running: root.scanning && root.visible && !root.still; from: 0; to: 360; duration: 1200; loops: Animation.Infinite }
            }
            MouseArea { id: rsMa; anchors.fill: parent; hoverEnabled: true; cursorShape: root.scanning ? Qt.ArrowCursor : Qt.PointingHandCursor; onClicked: if (!root.scanning) root.rescanClicked() }
        }
        SwSwitch {
            visible: root.hasPower
            pal: root.pal; still: root.still
            on: root.powered && !root.loading
            busy: root.loading
            onToggled: if (!root.loading) root.powerToggled()
        }
    }

    // ---- password prompt
    Rectangle {
        id: askBox
        visible: root.askFor !== ""
        Layout.fillWidth: true
        implicitHeight: 48
        radius: 24
        color: root.pal.fill
        border.width: pwIn.activeFocus ? root.pal.focusRing : 1
        border.color: pwIn.activeFocus ? root.pal.lineFocus : Qt.alpha(root.pal.accent, 0.5)
        RowLayout {
            anchors { fill: parent; leftMargin: 18; rightMargin: 6 }
            spacing: 8
            TextInput {
                id: pwIn
                Layout.fillWidth: true
                echoMode: TextInput.Password
                color: root.pal.text
                font.family: root.pal.uiFont; font.pixelSize: 14
                font.hintingPreference: Font.PreferNoHinting
                renderType: TextInput.QtRendering
                clip: true; selectByMouse: true
                Keys.onReturnPressed: if (!root.logBusy) root.passwordSubmitted(text)
                Keys.onEnterPressed: if (!root.logBusy) root.passwordSubmitted(text)
                Keys.onEscapePressed: root.askCancelled()
                Text {
                    visible: pwIn.text === ""
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    text: "Password for " + root.askFor
                    color: root.pal.muted
                    font: pwIn.font
                    elide: Text.ElideRight
                }
            }
            Rectangle {
                implicitWidth: joinTxt.implicitWidth + 28; implicitHeight: 36; radius: askBox.radius - 6
                color: joinMa.containsMouse && !root.logBusy ? Qt.alpha(root.pal.accent, 0.24) : root.pal.chosenFill
                transform: PressShrink { pal: root.pal; area: joinMa; on: !root.logBusy; still: root.still }
                Behavior on color { enabled: !root.still; ColorAnimation { duration: root.pal.dFast } }
                BusySweep { pal: root.pal; active: root.logBusy; outerRadius: parent.radius }
                Text { id: joinTxt; anchors.centerIn: parent; renderType: Text.QtRendering; text: "Join"; color: root.pal.chosenText; font.family: root.pal.uiFont; font.pixelSize: 13; font.weight: Font.Medium }
                MouseArea { id: joinMa; anchors.fill: parent; hoverEnabled: true; cursorShape: root.logBusy ? Qt.ArrowCursor : Qt.PointingHandCursor; onClicked: if (!root.logBusy) root.passwordSubmitted(pwIn.text) }
            }
            Text {
                renderType: Text.QtRendering
                text: "\u2715"; color: askXMa.containsMouse ? root.pal.text : root.pal.muted
                font.family: root.pal.uiFont; font.pixelSize: 13
                rightPadding: 8; leftPadding: 4
                transform: PressShrink { pal: root.pal; area: askXMa; still: root.still }
                MouseArea { id: askXMa; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.askCancelled() }
            }
        }
    }

    // ---- what the connection is doing, step by step
    Rectangle {
        id: logBox
        visible: root.log.length > 0
        Layout.fillWidth: true
        implicitHeight: Math.min(150, logCol.implicitHeight + 46)
        radius: 18
        color: root.pal.fill
        clip: true
        RowLayout {
            id: logHead
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 16; rightMargin: 12; topMargin: 8 }
            height: 26
            spacing: 6
            Text {
                visible: root.logBusy
                renderType: Text.QtRendering
                text: String.fromCodePoint(0xF0450); color: root.pal.accent
                font.family: root.pal.font; font.pixelSize: 12
                NumberAnimation on rotation { running: root.logBusy && logBox.visible && !root.still; from: 0; to: 360; duration: 1200; loops: Animation.Infinite }
            }
            Text {
                Layout.fillWidth: true
                renderType: Text.QtRendering
                elide: Text.ElideRight
                text: root.logBusy ? "Connecting to " + root.logTitle : root.logTitle
                color: root.pal.muted
                font.family: root.pal.uiFont; font.pixelSize: 12
            }
            Text {
                visible: !root.logBusy
                renderType: Text.QtRendering
                text: "\u2715"
                color: xma.containsMouse ? root.pal.text : root.pal.muted
                font.family: root.pal.uiFont; font.pixelSize: 12
                transform: PressShrink { pal: root.pal; area: xma; still: root.still }
                MouseArea { id: xma; anchors.fill: parent; anchors.margins: -10; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.logDismissed() }
            }
        }
        Flickable {
            id: logFl
            anchors { left: parent.left; right: parent.right; top: logHead.bottom; bottom: parent.bottom; leftMargin: 16; rightMargin: 16; bottomMargin: 10 }
            contentHeight: logCol.implicitHeight
            clip: true
            interactive: contentHeight > height
            RubberBand { pal: root.pal }
            onContentHeightChanged: contentY = Math.max(0, contentHeight - height)
            Column {
                id: logCol
                width: logFl.width
                spacing: 3
                Repeater {
                    model: root.log
                    delegate: Row {
                        required property var modelData
                        width: logCol.width
                        spacing: 8
                        Text {
                            width: 30
                            horizontalAlignment: Text.AlignRight
                            renderType: Text.QtRendering
                            text: modelData.secs + "s"
                            color: root.pal.mutedSoft
                            font.family: root.pal.mono; font.pixelSize: 12
                        }
                        Text {
                            width: parent.width - 38
                            wrapMode: Text.Wrap
                            renderType: Text.QtRendering
                            text: (modelData.lvl === "o" ? "\u2713 " : (modelData.lvl === "e" ? "\u2717 " : (modelData.lvl === "w" ? "! " : "\u00b7 "))) + modelData.text
                            color: modelData.lvl === "o" ? root.pal.good : (modelData.lvl === "e" ? root.pal.bad : (modelData.lvl === "w" ? root.pal.warn : root.pal.text))
                            font.family: root.pal.mono; font.pixelSize: 12
                        }
                    }
                }
            }
        }
    }

    SkeletonRows { pal: root.pal; loading: (root.loading || root.scanning) && root.items.length === 0; rowHeight: 54; rowRadius: 18; Layout.fillWidth: true }

    // ---- empty / checking / off
    Text {
        visible: root.realCount === 0 && !root.loading && !root.scanning
        Layout.fillWidth: true
        Layout.topMargin: 14
        Layout.bottomMargin: 14
        horizontalAlignment: Text.AlignHCenter
        renderType: Text.QtRendering
        text: root.loading ? "Checking..." : (root.powered || !root.hasPower ? root.emptyText : "Turned off")
        color: root.pal.muted
        font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody
    }

    // ---- the list
    Flickable {
        id: fl
        visible: root.items.length > 0 && !root.loading
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(list.implicitHeight, root.maxHeight)
        contentHeight: list.implicitHeight
        clip: true
        interactive: contentHeight > height
        RubberBand { pal: root.pal }

        Column {
            id: list
            width: fl.width
            spacing: 4
            Repeater {
                model: root.items
                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool heading: !!modelData.section
                    width: list.width
                    height: heading ? 32 : 58

                    Text {
                        visible: row.heading
                        anchors { left: parent.left; leftMargin: 6; bottom: parent.bottom; bottomMargin: 6 }
                        renderType: Text.QtRendering
                        text: String(row.modelData.section || "")
                        color: root.pal.muted
                        font.family: root.pal.uiFont; font.pixelSize: 12; font.letterSpacing: 0.2
                    }

                    Rectangle {
                        visible: !row.heading
                        anchors.fill: parent
                        radius: 18
                        color: row.modelData.active ? (ma.pressed ? Qt.alpha(root.pal.accent, 0.22) : Qt.alpha(root.pal.accent, 0.12)) : (ma.pressed ? root.pal.fillHover : (ma.containsMouse ? root.pal.fill : "transparent"))
                        Behavior on color { enabled: !root.still; ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curveFx } }
                        Row {
                            anchors { fill: parent; leftMargin: 11; rightMargin: 16 }
                            spacing: 14
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 38; height: 38; radius: 19
                                color: row.modelData.active ? Qt.alpha(root.pal.accent, 0.22) : root.pal.fill
                                Text {
                                    anchors.centerIn: parent
                                    renderType: Text.QtRendering
                                    text: row.modelData.glyph || ""
                                    color: row.modelData.active ? root.pal.accent : root.pal.muted
                                    font.family: root.pal.font; font.pixelSize: 17
                                }
                            }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 38 - 14 - 24 - 14
                                spacing: 2
                                Text {
                                    width: parent.width
                                    renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                                    text: row.modelData.title || ""
                                    elide: Text.ElideRight
                                    color: root.pal.text
                                    font.family: root.pal.uiFont; font.pixelSize: 14
                                    font.weight: row.modelData.active ? Font.Medium : Font.Normal
                                }
                                Text {
                                    visible: !!row.modelData.sub
                                    width: parent.width
                                    renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                                    text: row.modelData.sub || ""
                                    elide: Text.ElideRight
                                    color: root.pal.muted
                                    font.family: root.pal.uiFont; font.pixelSize: 12
                                }
                            }
                            GlyphFade {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 24
                                horizontalAlignment: Text.AlignRight
                                renderType: Text.QtRendering
                                glyph: row.modelData.active ? String.fromCodePoint(0xF012C) : ""
                                color: root.pal.accent
                                font.family: root.pal.font; font.pixelSize: 16
                            }
                        }
                        BusySweep { pal: root.pal; outerRadius: parent.radius; active: root.logBusy && !!row.modelData.title && row.modelData.title === root.logTitle }
                        MouseArea {
                            id: ma
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: root.logBusy && !!row.modelData.title && row.modelData.title === root.logTitle ? Qt.ArrowCursor : Qt.PointingHandCursor
                            onClicked: if (!(root.logBusy && !!row.modelData.title && row.modelData.title === root.logTitle)) root.picked(row.index)
                        }
                    }
                }
            }
        }
    }

    Text {
        visible: root.footer !== ""
        Layout.alignment: Qt.AlignHCenter
        renderType: Text.QtRendering
        text: root.footer
        color: fma.containsMouse ? root.pal.accent : root.pal.muted
        font.family: root.pal.uiFont; font.pixelSize: 12
        transform: PressShrink { pal: root.pal; area: fma; still: root.still }
        MouseArea { id: fma; anchors.fill: parent; anchors.margins: -10; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.footerClicked() }
    }
}
