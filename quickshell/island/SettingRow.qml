import QtQuick
import QtQuick.Layouts

// One Settings row: label, explanation, and the control that fits its type.
// Used by BOTH the side-panel page and the tree view, so a fix to a row (a slider, a drop-down, a toggle) is made once, here.
//
//   m    the row's data, as written in SettingsRows (type: toggle | tool | action | slider | seg | chips | acts | custom | divider)
//   st   the Settings scope: state and helpers (get, change, flip, descOf, useDrop, action, ...)
//
// The two views differ only in the knobs below; their defaults are the side panel's.
// The parent places the row (x, y, width) and reads implicitHeight.
ColumnLayout {
    id: row
    required property var m
    required property var st

    // ---- knobs (the tree view sets these)
    property int labelSize: st.pal.tBody + 1      // the label's text size
    property int descSize: 12                     // the explanation's text size
    property real descLine: 1.25                  // ... and its line height
    property int labelReserve: 120                // room kept free beside a long label for the control
    property int controlAlign: Qt.AlignVCenter    // where the toggle / button sits next to the label
    property bool infoInline: false               // false: the small "i" opens the full text in a dialog. true: a "?" that unfolds it in place
    property bool autoDrop: true                  // a long choice list turns into a drop-down by itself (st.useDrop); false: only when the row says drop: true
    property bool shortSegInline: true            // a seg with up to 3 short choices sits on the right of the label, not under it
    property bool confirmFlip: true               // a toggle with a long explanation asks first (st.flip)
    property bool customActive: true              // false while the group is folded shut: its custom widget is not built yet
    property bool disHover: false                 // the parent's "disabled row" mouse area is hovered: show what to turn on

    // ---- derived
    readonly property bool off: st.isOff(m)
    readonly property string descText: st.descOf(m)
    readonly property bool longDesc: infoInline ? (st.pal.hideHints && descText !== "")
                                                : (descText !== "" && (st.pal.hideHints || descText.length > 70))
    property bool descOpen: false
    property bool descPeek: false
    readonly property bool dropped: autoDrop ? st.useDrop(m) : m.drop === true
    readonly property bool shortSeg: shortSegInline && m.type === "seg" && !dropped && m.opts.length <= 3
                                     && m.opts.every(function (x) { return String(x.t).length <= 14 })
    readonly property bool wideChoice: !dropped && ((m.type === "seg" && !shortSeg) || m.type === "chips")
    readonly property bool isDivider: m.type === "divider"

    opacity: off ? 0.45 : 1

    // ---- label + explanation (left), small control (right)
    RowLayout {
        Layout.fillWidth: true
        visible: row.m.type !== "custom"
        spacing: 16

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text {
                    font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering
                    Layout.maximumWidth: Math.max(60, row.width - row.labelReserve)
                    text: row.isDivider ? (row.st.pal.calm ? (row.m.label || "") : (row.m.label || "").toUpperCase()) : (row.m.label || "")
                    color: row.isDivider ? row.st.pal.muted : row.st.pal.text
                    font.family: row.st.pal.uiFont
                    font.pixelSize: row.isDivider ? 12 : row.labelSize
                    font.weight: Font.Medium
                    font.letterSpacing: row.st.pal.calm ? 0.2 : (row.isDivider ? 1.6 : 0)
                    wrapMode: Text.WordWrap
                    PressTint { pal: row.st.pal; area: flipMa }
                    MouseArea { id: flipMa; hoverEnabled: true; anchors.fill: parent; enabled: row.m.type === "toggle"; visible: enabled; cursorShape: Qt.PointingHandCursor; onClicked: row.flipIt() }      // the name flips it too
                }
                // the small "i" / "?" that opens a long explanation
                Rectangle {
                    visible: row.longDesc && !(row.infoInline && row.st.pal.zen)
                    Layout.preferredWidth: 18; Layout.preferredHeight: 18; radius: 9
                    color: row.descOpen ? Qt.alpha(row.st.pal.accent, 0.22) : (infoMa.containsMouse && row.infoInline ? Qt.alpha(row.st.pal.surfaceHi, 0.9) : "transparent")
                    border.width: 1
                    border.color: row.descOpen ? Qt.alpha(row.st.pal.accent, 0.5) : row.st.pal.lineSoft
                    Text {
                        font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering
                        anchors.centerIn: parent
                        text: row.infoInline ? "?" : "i"
                        color: row.descOpen ? row.st.pal.accent : row.st.pal.muted
                        font.family: row.st.pal.uiFont; font.pixelSize: 12; font.weight: Font.Medium
                    }
                    transform: PressShrink { pal: row.st.pal; area: infoMa }
                    MouseArea {
                        id: infoMa
                        anchors.fill: parent; anchors.margins: -7
                        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onContainsMouseChanged: if (row.infoInline) row.descPeek = containsMouse
                        onClicked: row.showInfo()
                    }
                }
                Item { Layout.fillWidth: true }
            }

            // the explanation: the whole text, or folded behind the "i" / "?" (Hide explanations)
            Text {
                font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering
                Layout.fillWidth: true
                visible: text !== "" && (!row.longDesc || row.descOpen || row.descPeek || (row.m.dis !== undefined && row.disHover))
                text: (row.m.dis !== undefined && row.disHover) ? row.m.dis : row.descText
                color: row.st.pal.muted
                font.family: row.st.pal.uiFont; font.pixelSize: row.descSize
                lineHeight: row.descLine
                wrapMode: Text.WordWrap
                PressTint { pal: row.st.pal; area: descMa }
                MouseArea { id: descMa; hoverEnabled: true; anchors.fill: parent; enabled: row.longDesc; cursorShape: Qt.PointingHandCursor; onClicked: row.showInfo() }
            }
        }

        // the control on the right
        Toggle {
            visible: row.m.type === "toggle" || row.m.type === "tool"
            Layout.alignment: row.controlAlign
            pal: row.st.pal
            on: row.st.boolVal(row.m)
            busy: row.m.type === "tool" && row.st.toolPending === row.m.key
            onToggled: row.flipIt()
        }
        ActionChip {
            visible: row.m.type === "action"
            Layout.alignment: row.controlAlign
            pal: row.st.pal
            label: row.m.btn || ""
            doneLabel: row.m.done || ""
            disabled: row.off
            onClicked: row.runAction(row.m)
        }
        Row {
            visible: row.shortSeg
            Layout.alignment: row.controlAlign
            spacing: 8
            Repeater {
                model: row.shortSeg ? row.m.opts : []
                delegate: Chip {
                    required property var modelData
                    maxLabel: 1000
                    pal: row.st.pal
                    label: modelData.t
                    on: row.st.same(row.st.get(row.m.key), modelData.v)
                    onClicked: row.st.change(row.m.key, modelData.v)
                }
            }
        }
    }

    // ---- sliders sit on their own full-width line, so every one lines up
    Slider {
        visible: row.m.type === "slider"
        Layout.fillWidth: true
        pal: row.st.pal
        glyph: String.fromCodePoint(row.m.glyph || 0xF0335)
        value: row.m.type === "slider" ? Math.max(0, Math.min(1, (row.st.num(row.m) - row.m.min) / (row.m.max - row.m.min))) : 0
        readout: row.m.type === "slider" ? row.st.fmt(row.m, row.st.num(row.m)) : ""
        onMoved: v => {
            var raw = row.m.min + v * (row.m.max - row.m.min)
            var q = Math.round(raw / row.m.step) * row.m.step
            row.st.change(row.m.key, Math.round(q * 1000) / 1000)
        }
    }

    // ---- pick one (seg) / switch several on and off (chips: every chip flips its own key)
    Flow {
        Layout.fillWidth: true
        visible: row.wideChoice
        spacing: 8
        Repeater {
            model: row.wideChoice ? row.m.opts : []
            delegate: Chip {
                required property var modelData
                maxLabel: 1000
                visible: row.m.type !== "chips" || !modelData.when || row.st.whenOk(modelData.when)
                pal: row.st.pal
                label: modelData.t
                on: row.m.type === "chips" ? !!row.st.get(modelData.k) : row.st.same(row.st.get(row.m.key), modelData.v)
                onClicked: row.m.type === "chips" ? row.st.change(modelData.k, !row.st.get(modelData.k)) : row.st.change(row.m.key, modelData.v)
            }
        }
    }

    // ---- a drop-down instead of a row of buttons (drop: true, or a long list)
    SDrop {
        Layout.preferredWidth: 300
        Layout.alignment: Qt.AlignLeft
        visible: row.dropped
        pal: row.st.pal
        multi: row.m.type === "chips"
        items: row.dropped ? row.st.dropItems(row.m) : []
        summary: row.dropped ? row.st.dropSummary(row.m) : ""
        onPicked: i => row.st.dropPick(row.m, i)
    }

    // ---- several buttons in one row
    Flow {
        Layout.fillWidth: true
        visible: row.m.type === "acts"
        spacing: 8
        Repeater {
            model: row.m.type === "acts" ? row.m.btns : []
            delegate: ActionChip {
                required property var modelData
                visible: !modelData.when || row.st.whenOk(modelData.when)
                pal: row.st.pal
                label: modelData.btn || ""
                doneLabel: modelData.done || ""
                disabled: row.off
                onClicked: row.runAction(modelData)
            }
        }
    }

    // ---- wallpaper picker, default apps, colour swatches ... (a page of its own, see leafComp)
    Loader {
        Layout.fillWidth: true
        visible: row.m.type === "custom"
        active: row.m.type === "custom" && row.customActive
        sourceComponent: row.st.leafComp(row.m.name)
    }

    // ---- what a click does
    function showInfo() {
        if (infoInline) descOpen = !descOpen
        else st.askInfo(m)
    }
    function flipIt() {
        if (confirmFlip) st.flip(m)
        else if (m.type === "tool") st.toolFlip(m.key)
        else st.change(m.key, !st.boolVal(m))
    }
    function runAction(a) {
        if (off) return
        st.action(a.id)
        if (a.close) st.hide()
    }
}
