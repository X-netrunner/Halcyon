import QtQuick
import QtQuick.Layouts

// Drop-down list the bottom-right panel uses for Wi-Fi networks, Bluetooth devices and audio devices.
// items: [{ title, sub, glyph, active }]  or a heading row: { section: "Output" }
Rectangle {
    id: root
    property var pal
    property string title: ""
    property var items: []
    property bool hasPower: false
    property bool powered: true
    property bool scanning: false
    property bool loading: false            // the first answer has not come yet: show "Checking" instead of a guessed Off
    property string emptyText: "Nothing found"
    property string footer: ""              // last row, e.g. "Open network settings"
    property int maxHeight: 200
    // Wi-Fi password prompt: set askFor to an SSID and the input row appears
    property string askFor: ""
    // Wi-Fi connection log (scripts/wifi-connect.sh): [{ lvl: "i" | "o" | "w" | "e", secs, text }], shown while connecting and after
    property var log: []
    property bool logBusy: false
    property string logTitle: ""
    property string busyTitle: ""          // the row that is connecting now
    signal logDismissed()
    signal picked(int index)
    signal powerToggled()
    signal rescanClicked()
    signal footerClicked()
    signal passwordSubmitted(string pw)
    signal askCancelled()

    readonly property int realCount: {
        var n = 0
        for (var i = 0; i < items.length; i++) if (!items[i].section) n++
        return n
    }

    property string pwDraft: ""            // kept here, so a rescan that rebuilds the rows does not lose it
    readonly property bool askRow: items.some(function (x) { return x.title === askFor })
    onAskForChanged: pwDraft = ""
    Component {
        id: pwField
        Rectangle {
            implicitHeight: 36
            radius: root.radius - col.anchors.margins - (parent ? parent.x : 0)
            color: root.pal.bg
            border.width: pwIn.activeFocus ? root.pal.focusRing : 1
            border.color: pwIn.activeFocus ? root.pal.lineFocus : Qt.alpha(root.pal.accent, 0.5)
            RowLayout {
                anchors { fill: parent; leftMargin: 12; rightMargin: 6 }
                spacing: 8
                TextInput { font.hintingPreference: Font.PreferNoHinting;
                    id: pwIn
                    Component.onCompleted: { text = root.pwDraft; Qt.callLater(function () { if (pwIn) pwIn.forceActiveFocus() }) }
                    onTextEdited: root.pwDraft = text
                    Layout.fillWidth: true
                    echoMode: TextInput.Password
                    color: root.pal.text
                    font.family: root.pal.uiFont
                    font.pixelSize: 13
                    clip: true
                    selectByMouse: true
                    Keys.onReturnPressed: if (!root.logBusy) root.passwordSubmitted(text)
                    Keys.onEnterPressed: if (!root.logBusy) root.passwordSubmitted(text)
                    Keys.onEscapePressed: root.askCancelled()
                    Text { 
                        visible: pwIn.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Password for " + root.askFor
                        color: root.pal.muted
                        font: pwIn.font
                        elide: Text.ElideRight
                        width: parent.width
                    }
                }
                Chip { pal: root.pal; implicitHeight: 28; label: "Join"; on: true; busy: root.logBusy; onClicked: root.passwordSubmitted(pwIn.text) }
                Chip { pal: root.pal; implicitHeight: 28; label: "✕"; onClicked: root.askCancelled() }
            }
        }
    }

    implicitHeight: col.implicitHeight + 24
    radius: pal.rLg
    color: Qt.alpha(pal.surface, 0.55)
    border.width: pal.calm ? 0 : 1
    border.color: pal.lineSoft
    transform: GrowFrom { pal: root.pal; shown: root.visible; ox: root.width / 2; oy: 0 }

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            BoxTitle { pal: root.pal; size: root.pal.tBody; title: root.title }
            Row {
                visible: root.scanning || root.loading
                spacing: 4
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    anchors.verticalCenter: parent.verticalCenter
                    text: String.fromCodePoint(0xF0450)
                    color: root.pal.accent
                    font.family: root.pal.font
                    font.pixelSize: 13
                    rotation: 0
                    NumberAnimation on rotation {
                        running: (root.scanning || root.loading) && root.visible && root.pal.motion > 0.3
                        from: 0; to: 360; duration: 1200; loops: Animation.Infinite
                    }
                }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.loading ? "Checking" : "Scanning"
                    color: root.pal.muted
                    font.family: root.pal.uiFont
                    font.pixelSize: 12
                }
            }
            RoundBtn {
                visible: root.hasPower && root.powered && !root.loading
                pal: root.pal
                size: 26
                glyph: String.fromCodePoint(0xF0450)
                onClicked: root.rescanClicked()
            }
            Chip {
                visible: root.hasPower
                pal: root.pal
                implicitHeight: 26
                label: root.loading ? "..." : (root.powered ? "On" : "Off")
                on: root.powered && !root.loading
                opacity: root.loading ? 0.5 : 1
                onClicked: if (!root.loading) root.powerToggled()
            }
        }

        // password prompt: it opens inside the clicked row (below); here only if that network has no row
        Loader {
            Layout.fillWidth: true
            active: root.askFor !== "" && !root.askRow
            visible: active
            sourceComponent: pwField
        }

        // what the connection is doing, step by step (obtaining the IP, authenticating ...)
        SkeletonRows { pal: root.pal; loading: (root.loading || root.scanning) && root.items.length === 0; rowRadius: 14; Layout.fillWidth: true }
        Rectangle {
            id: logBox
            visible: root.log.length > 0
            Layout.fillWidth: true
            implicitHeight: Math.min(150, logCol.implicitHeight + 40)
            radius: 13
            color: Qt.alpha(root.pal.bg, 0.7)
            border.width: 1
            border.color: root.pal.lineSoft
            clip: true
            RowLayout {
                id: logHead
                anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 12; rightMargin: 6; topMargin: 4 }
                height: 26
                spacing: 6
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    visible: root.logBusy
                    text: String.fromCodePoint(0xF0450)
                    color: root.pal.accent
                    font.family: root.pal.font
                    font.pixelSize: 12
                    NumberAnimation on rotation { running: root.logBusy && logBox.visible && root.pal.motion > 0.3; from: 0; to: 360; duration: 1200; loops: Animation.Infinite }
                }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.logBusy ? "Connecting to " + root.logTitle : root.logTitle
                    color: root.pal.muted
                    font.family: root.pal.uiFont
                    font.pixelSize: 12
                }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    visible: !root.logBusy
                    text: "✕"
                    color: xma.containsMouse ? root.pal.text : root.pal.muted
                    font.family: root.pal.uiFont
                    font.pixelSize: 12
                    rightPadding: 4
                    transform: PressShrink { pal: root.pal; area: xma }
                    MouseArea { id: xma; anchors.fill: parent; anchors.margins: -10; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.logDismissed() }
                }
            }
            Flickable {
                id: logFl
                anchors { left: parent.left; right: parent.right; top: logHead.bottom; bottom: parent.bottom; leftMargin: 12; rightMargin: 12; bottomMargin: 8 }
                contentHeight: logCol.implicitHeight
                clip: true
                interactive: contentHeight > height
                RubberBand { pal: root.pal }
                onContentHeightChanged: contentY = Math.max(0, contentHeight - height)      // follow the newest line
                Column {
                    id: logCol
                    width: logFl.width
                    spacing: 2
                    Repeater {
                        model: root.log
                        delegate: Row {
                            required property var modelData
                            width: logCol.width
                            spacing: 8
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                width: 30
                                horizontalAlignment: Text.AlignRight
                                text: modelData.secs + "s"
                                color: root.pal.mutedSoft
                                font.family: root.pal.mono
                                font.pixelSize: 12
                            }
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                width: parent.width - 38
                                wrapMode: Text.Wrap
                                text: (modelData.lvl === "o" ? "\u2713 " : (modelData.lvl === "e" ? "\u2717 " : (modelData.lvl === "w" ? "! " : "\u00b7 "))) + modelData.text
                                color: modelData.lvl === "o" ? root.pal.good : (modelData.lvl === "e" ? root.pal.bad : (modelData.lvl === "w" ? root.pal.warn : root.pal.text))
                                font.family: root.pal.mono
                                font.pixelSize: 12
                            }
                        }
                    }
                }
            }
        }

        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            visible: root.realCount === 0 && !root.loading && !root.scanning
            Layout.fillWidth: true
            Layout.topMargin: 4
            Layout.bottomMargin: 4
            horizontalAlignment: Text.AlignHCenter
            text: root.loading ? "Checking..." : (root.powered || !root.hasPower ? root.emptyText : "Turned off")
            color: root.pal.muted
            font.family: root.pal.uiFont
            font.pixelSize: 12
        }

        Flickable {
            id: fl
            visible: root.items.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(list.implicitHeight, root.maxHeight)
            contentHeight: list.implicitHeight
            clip: true
            interactive: contentHeight > height
            RubberBand { pal: root.pal }

            Column {
                id: list
                width: fl.width
                spacing: 2
                Repeater {
                    model: root.items
                    delegate: Item {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property bool heading: !!modelData.section
                        readonly property bool asking: !heading && root.askFor !== "" && modelData.title === root.askFor
                        readonly property bool rowBusy: !heading && !!modelData.title && (modelData.title === root.busyTitle || (root.logBusy && modelData.title === root.logTitle))
                        width: list.width
                        height: heading ? 26 : (asking ? 82 : 42)
                        Behavior on height { enabled: root.pal.motion > 0.05; NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                        clip: true
                        onHeightChanged: if (asking) fl.contentY = Math.max(fl.contentY, Math.min(y, y + height - fl.height))

                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            visible: row.heading
                            anchors { left: parent.left; leftMargin: 6; bottom: parent.bottom; bottomMargin: 4 }
                            text: root.pal.calm ? String(row.modelData.section || "") : String(row.modelData.section || "").toUpperCase()     // ordinary rows have no section
                            color: root.pal.muted
                            font.family: root.pal.uiFont
                            font.pixelSize: 12
                            font.letterSpacing: root.pal.calm ? 0.2 : (1)
                        }

                        Rectangle {
                            visible: !row.heading
                            anchors.fill: parent
                            radius: root.radius - col.anchors.margins
                            color: row.modelData.active ? (ma.pressed && !row.rowBusy ? Qt.alpha(root.pal.accent, 0.25) : Qt.alpha(root.pal.accent, 0.18))
                                 : (ma.pressed && !row.rowBusy ? Qt.alpha(root.pal.accent, 0.16) : (ma.containsMouse && !row.rowBusy ? Qt.alpha(root.pal.accent, 0.09) : "transparent"))
                            border.width: row.modelData.active ? 1 : 0
                            border.color: root.pal.calm ? root.pal.line : Qt.alpha(root.pal.accent, 0.45)
                            Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }

                            Row {
                                anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 10; rightMargin: 10 }
                                height: 42
                                spacing: 10
                                GlyphFade { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 22
                                    glyph: row.modelData.glyph || ""
                                    color: row.modelData.active ? root.pal.accent : root.pal.muted
                                    font.family: root.pal.font
                                    font.pixelSize: 16
                                }
                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 22 - 22 - 20
                                    spacing: 0
                                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                        width: parent.width
                                        text: row.modelData.title || ""
                                        elide: Text.ElideRight
                                        color: root.pal.text
                                        font.family: root.pal.uiFont
                                        font.pixelSize: 12
                                        font.weight: row.modelData.active ? Font.Medium : Font.Normal
                                    }
                                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                        visible: !!row.modelData.sub
                                        width: parent.width
                                        font.features: ({ "zero": 1 }); text: row.modelData.sub || ""
                                        elide: Text.ElideRight
                                        color: root.pal.muted
                                        font.family: root.pal.uiFont
                                        font.pixelSize: 12
                                    }
                                }
                                Item {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 22; height: 16
                                    // drawn as a row becomes the connected one
                                    CheckDraw { anchors.right: parent.right; width: 16; height: 16; visible: !!row.modelData.active; pal: root.pal; color: root.pal.accent }
                                }
                            }
                            BusySweep { pal: root.pal; outerRadius: parent.radius; active: row.rowBusy }
                            MouseArea {
                                id: ma
                                anchors { left: parent.left; right: parent.right; top: parent.top }
                                height: 42
                                hoverEnabled: true
                                cursorShape: row.rowBusy ? Qt.ArrowCursor : Qt.PointingHandCursor
                                onClicked: if (!row.rowBusy) root.picked(row.index)
                            }
                            Loader {
                                x: 4; y: 42
                                width: parent.width - 8
                                active: row.asking
                                sourceComponent: pwField
                            }
                        }
                    }
                }
            }
        }

        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            visible: root.footer !== ""
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 2
            text: root.footer
            color: fma.containsMouse ? root.pal.accent : root.pal.muted
            font.family: root.pal.uiFont
            font.pixelSize: 12
            transform: PressShrink { pal: root.pal; area: fma }
            MouseArea { id: fma; anchors.fill: parent; anchors.margins: -10; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.footerClicked() }
        }
    }
}
