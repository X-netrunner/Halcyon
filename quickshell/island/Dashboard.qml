import QtQuick

// The dashboard of a rail bar: ONE box, one look. A quiet strip of three tabs on top, Media, Calendar and Performance, and the page of the
// chosen tab under it, with plenty of air round everything. Calendar is the middle tab and the one it opens on: it is in the spotlight (a
// soft pill glides behind it, full colour) and the other two are faded back; click one and it takes the spotlight. Switching slides the
// pages sideways and the box glides to the new page's height; the wheel over the strip and the Left / Right keys step through the tabs.
// RailPages.qml hangs it from the top edge of the screen (or grows it out of the middle island), centred. The box's size is
// implicitWidth / implicitHeight; RailPages.qml and Glass only read those two. (The Bento and Command styles are gone: one dashboard.)
//
// Left out on purpose: Caelestia's weather and its user / uptime card. Halcyon's weather lives in a desktop widget that is not fed to this
// window; showing it here would have meant inventing data.
Item {
    id: root
    property var pal
    property var player: null
    property var cava: []
    property var stats: ({})
    property var gpu: ({ gpu: 0, state: "none" })
    property var specs: ({})
    property var disks: ({ disks: [] })
    property var net: ({})
    property string profile: "balanced"
    property string profileLabel: "Balanced"
    property bool autoPower: false
    property string autoNote: ""
    property string sysmode: ""
    property var cal: null                   // the Calendar scope (Calendar.qml): the month, the events
    property int tab: 1                      // 0 = Media, 1 = Calendar (the default), 2 = Performance
    property bool open: false                // the box is shown: the tabs only read / sample while it is
    property bool showStats: false           // the optional stat strip under the Calendar page (opt.dashStrip)
    readonly property bool tabsOn: true

    signal tabPicked(int index)
    signal openCalendar()
    signal openMusic(string tab)
    signal toggleWifi()
    signal toggleBt()
    signal setProfile(string p)
    signal setAuto()

    readonly property int pad: 28
    readonly property int paneW: 704
    readonly property int stripH: 44
    readonly property int stripGap: 20           // the air between the strip and the page
    // the height of the page that is shown: the box glides from one page's height to the other's
    property real viewH: tab === 0 ? music.implicitHeight : (tab === 1 ? calTab.implicitHeight : perf.implicitHeight)
    Behavior on viewH { NumberAnimation { duration: root.pal.dSlow; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }

    // the stat strip under the Calendar page: its room opens and closes with the tab
    property real statSpace: (showStats && tab === 1) ? 72 : 0
    Behavior on statSpace { NumberAnimation { duration: root.pal.dSlow; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
    readonly property real tabsH: pad + stripH + stripGap + viewH + statSpace + pad
    implicitWidth: paneW + pad * 2
    implicitHeight: tabsH

    function step(d) { var t = Math.max(0, Math.min(2, root.tab + d)); if (t !== root.tab) root.tabPicked(t) }

    // ---- the tab strip
    Item {
        id: strip
        x: root.pad; y: root.pad
        width: root.paneW
        height: root.stripH
        // the spotlight: one soft pill behind the current tab, gliding to the next one
        Rectangle {
            id: spot
            readonly property Item t: root.tab === 0 ? tabMedia : (root.tab === 1 ? tabCal : tabPerf)
            x: t.x + 14
            y: 0
            width: t.width - 28
            height: root.stripH
            radius: height / 2
            color: Qt.alpha(root.pal.accent, 0.12)
            Behavior on x { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
        }
        Row {
            id: tabs
            width: parent.width
            height: root.stripH
            DashTab {
                id: tabMedia
                width: tabs.width / 3; height: root.stripH
                pal: root.pal
                glyph: String.fromCodePoint(0xF075A)
                label: "Media"
                current: root.tab === 0
                onClicked: root.tabPicked(0)
            }
            DashTab {
                id: tabCal
                width: tabs.width / 3; height: root.stripH
                pal: root.pal
                glyph: String.fromCodePoint(0xF00ED)
                label: "Calendar"
                current: root.tab === 1
                onClicked: root.tabPicked(1)
            }
            DashTab {
                id: tabPerf
                width: tabs.width / 3; height: root.stripH
                pal: root.pal
                glyph: String.fromCodePoint(0xF04C5)
                label: "Performance"
                current: root.tab === 2
                onClicked: root.tabPicked(2)
            }
        }
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: e => { if (e.angleDelta.y < 0) root.step(1); else if (e.angleDelta.y > 0) root.step(-1) }
        }
    }
    // ---- the pages: side by side, the strip slides them
    Item {
        id: view
        x: root.pad
        y: root.pad + root.stripH + root.stripGap
        width: root.paneW
        height: root.viewH
        clip: true

        Row {
            id: panes
            x: -root.tab * root.paneW
            Behavior on x { NumberAnimation { duration: root.pal.dSlow; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }

            MusicTab {
                id: music
                width: root.paneW
                height: root.viewH
                pal: root.pal
                player: root.player
                cava: root.cava
                active: root.open && root.tab === 0
                opacity: root.tab === 0 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                onOpenMusic: t => root.openMusic(t)
            }
            CalTab {
                id: calTab
                width: root.paneW
                height: root.viewH
                pal: root.pal
                cal: root.cal
                active: root.open && root.tab === 1
                opacity: root.tab === 1 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                onOpenFull: root.openCalendar()
            }
            PerfTab {
                id: perf
                width: root.paneW
                height: root.viewH
                pal: root.pal
                stats: root.stats
                gpu: root.gpu
                specs: root.specs
                disks: root.disks
                net: root.net
                profile: root.profile
                profileLabel: root.profileLabel
                autoPower: root.autoPower
                autoNote: root.autoNote
                sysmode: root.sysmode
                active: root.open && root.tab === 2
                opacity: root.tab === 2 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                onToggleWifi: root.toggleWifi()
                onToggleBt: root.toggleBt()
                onSetProfile: p => root.setProfile(p)
                onSetAuto: root.setAuto()
            }
        }
    }
    // ---- the optional stat strip under the Calendar page
    DashStrip {
        id: statStrip
        pal: root.pal
        player: root.player
        stats: root.stats
        gpu: root.gpu
        x: root.pad
        y: root.pad + root.stripH + root.stripGap + root.viewH + 12
        width: root.paneW
        height: 56
        opacity: (root.showStats && root.tab === 1) ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
    }
}
