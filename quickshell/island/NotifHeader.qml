import QtQuick
import QtQuick.Layouts

// The notification box's header, used by the notification centre (NotifBox.qml) and the bar's drop-down (NotifCentre.qml):
//
//     (switch)        Notifications        (clear)
//
// The two buttons only highlight under the pointer: no hover bubble, nothing expands.
// (it used to show the total number under the title; that is gone: the list shows how many there are)
// Both buttons are icon-only and the same size, so the title sits exactly in the middle (it stays there when Clear is hidden: the
// space is kept). The left button is Do not disturb or Airplane mode, as chosen in Settings > Panels & notifications > Header switch.
RowLayout {
    id: hd
    property var pal
    property int count: 0
    property bool dnd: false
    property bool airplane: false
    property string quick: "dnd"            // dnd | airplane
    signal quickClicked()
    signal clearClicked()
    readonly property bool plane: quick === "airplane"
    readonly property bool quickOn: plane ? airplane : dnd

    spacing: 8

    Chip {
        Layout.preferredWidth: 32
        Layout.preferredHeight: 32
        pal: hd.pal
        padX: 0
        glyph: String.fromCodePoint(hd.plane ? 0xF001D : 0xF009B)
        on: hd.quickOn
        onClicked: hd.quickClicked()
    }
    BoxTitle {
        pal: hd.pal
        title: "Notifications"
        sub: ""                                           // no total: the count is only used to enable Clear all
    }
    Chip {
        Layout.preferredWidth: 32
        Layout.preferredHeight: 32
        pal: hd.pal
        padX: 0
        glyph: String.fromCodePoint(0xF01B4)
        enabled: hd.count > 0
        opacity: hd.count > 0 ? 1 : 0           // hidden but its room is kept: the title stays in the middle
        onClicked: hd.clearClicked()
    }
}
