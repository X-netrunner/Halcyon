import QtQuick
import QtQuick.Layouts
import "WidgetData.js" as WD

// Settings > Appearance > Widget builder: a line about the desktop widgets and the buttons that open the builders.
// (WidgetBuilderWindow.qml: one widget at a time, its style and look.  DesktopEditor.qml: drag them where you want them.)
ColumnLayout {
    id: wb
    property var pal
    property var opt: ({})
    property string target: "desktop"          // which screen's widgets this page is about: "desktop" or "lock"
    readonly property bool lockT: target === "lock"
    signal openRequested(string which)         // which = "desktop" or "lock"
    signal placeRequested(string which)
    signal clearRequested(string which)

    width: parent ? parent.width : 0
    spacing: 10

    readonly property var layout: WD.normalizeFor(opt ? opt[WD.keyOf(target)] : null, target)
    readonly property string names: {
        var n = [], a = layout.items
        for (var i = 0; i < a.length && i < 8; i++) n.push(WD.nameOf(a[i].type))
        return n.join(", ") + (a.length > 8 ? " and " + (a.length - 8) + " more" : "")
    }

    SegSwitch {
        Layout.alignment: Qt.AlignLeft
        pal: wb.pal
        options: [{ k: "desktop", t: "Desktop" }, { k: "lock", t: "Lock screen" }]
        current: wb.target
        onPicked: k => wb.target = k
    }
    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        Layout.fillWidth: true
        text: wb.lockT ? "Time, music, usage, battery, weather and more on the lock screen. They only show things; private ones are marked."
              : "Time, usage, music, notes and more, each with its own layouts and look."
        color: wb.pal.muted; font.family: wb.pal.uiFont; font.pixelSize: 12; lineHeight: 1.3; wrapMode: Text.WordWrap
    }
    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        Layout.fillWidth: true
        text: wb.layout.items.length === 0 ? (wb.lockT ? "No widgets on the lock screen yet." : "No widgets yet.") : (wb.layout.items.length + (wb.layout.items.length === 1 ? " widget: " : " widgets: ") + wb.names)
        color: wb.pal.text; font.family: wb.pal.uiFont; font.pixelSize: wb.pal.tCap; lineHeight: 1.3; wrapMode: Text.WordWrap
    }
    ActionRow {
        Layout.fillWidth: true
        gap: 8
        pal: wb.pal
        controls: [
            ActionChip { pal: wb.pal; label: "Open the widget builder"; on: true; onClicked: wb.openRequested(wb.target) },
            ActionChip { pal: wb.pal; label: wb.lockT ? "Place them on the lock screen" : "Place them on the desktop"; onClicked: wb.placeRequested(wb.target) },
            ActionChip { pal: wb.pal; label: "Remove all"; doneLabel: "Removed"; disabled: wb.layout.items.length === 0; onClicked: wb.clearRequested(wb.target) }
        ]
    }
}
