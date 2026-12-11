import QtQuick
import QtQuick.Layouts

// The tab strip every builder window shows under its header, so Bar / Desktop / Widgets / Notifications / Lock & login are one place with five tabs.
// (Lock screen and Login screen are two tabs INSIDE the one Lock & login window; a current of lock lights that tab too.)
//   BuilderTabs { pal: root.pal; current: "bar"; onPicked: k => root.tabPicked(k) }
// Settings.qml (switchBuilder) closes the window you are in and opens the picked one; the card fades over, nothing is lost.
Item {
    id: tabs
    property var pal
    property string current: "bar"          // bar | desktop | widget | notif | login (lock counts as login)
    signal picked(string k)
    Layout.fillWidth: true
    implicitHeight: 34
    SegSwitch {
        anchors.horizontalCenter: parent.horizontalCenter
        pal: tabs.pal
        options: [{ k: "bar", t: "Bar" }, { k: "desktop", t: "Desktop" }, { k: "widget", t: "Widgets" }, { k: "notif", t: "Notifications" }, { k: "login", t: "Lock & login" }]
        current: tabs.current === "lock" ? "login" : tabs.current
        onPicked: k => { if (k !== tabs.current) tabs.picked(k) }
    }
}
