import QtQuick
import QtQuick.Layouts

// The tab strip every builder window shows under its header, so Bar / Desktop / Widgets / Notifications / Login are one place with five tabs.
//   BuilderTabs { pal: root.pal; current: "bar"; onPicked: k => root.tabPicked(k) }
// Settings.qml (switchBuilder) closes the window you are in and opens the picked one; the card fades over, nothing is lost.
Item {
    id: tabs
    property var pal
    property string current: "bar"          // bar | desktop | widget | notif | login
    signal picked(string k)
    Layout.fillWidth: true
    implicitHeight: 34
    SegSwitch {
        anchors.horizontalCenter: parent.horizontalCenter
        pal: tabs.pal
        options: [{ k: "bar", t: "Bar" }, { k: "desktop", t: "Desktop" }, { k: "widget", t: "Widgets" }, { k: "notif", t: "Notifications" }, { k: "login", t: "Login" }]
        current: tabs.current
        onPicked: k => { if (k !== tabs.current) tabs.picked(k) }
    }
}
