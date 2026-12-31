import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "DeskSpots.js" as DS

// The "background apps" corner box: apps running in the background, opened from a screen corner by hovering or clicking.
// Its own window, split out of shell.qml. shell.qml gives it two things and reads a few members back:
//   root  the shell (settings, frame sizes and the other state this box follows)    pal  the look
//   open / hovering / pinnedOpen / togglePin() / syncHover() / extHover   how the rest of the shell opens and closes it
//   bgApps   the box inside it (shell.qml reads its count for the bar badge)
PanelWindow {
    id: appsWin
    required property var root
    required property var pal
    property alias bgApps: bgPanel
    visible: !root.startHold

    // the corner it opens from (Desktop builder > Where the boxes open): default bottom-left
    readonly property string spot: root.boxSpots.apps
    // opens from its tag (any edge, anywhere along it); with no tag, from its corner (see the utilities box)
    readonly property var org: DS.originOf(root.opt, "apps", spot)
    readonly property bool atR: org.atR
    readonly property bool atB: org.atB
    readonly property bool oSide: org.custom && org.side
    readonly property bool oVert: org.custom && !org.side
    readonly property real oMargin: root.frameOn ? root.frameT + 12 : 16
    readonly property real offY: oSide ? DS.along(org.pos, appsWin.height, bgPanel.height + 30, oMargin) : 0
    readonly property real offX: oVert ? DS.along(org.pos, appsWin.width, bgPanel.width + 30, oMargin) : 0
    anchors { top: appsWin.oSide ? true : !appsWin.atB; bottom: appsWin.oSide ? true : appsWin.atB; left: appsWin.oVert ? true : !appsWin.atR; right: appsWin.oVert ? true : appsWin.atR }
    // fixed size, see the utilities box (a surface that resizes under a parked pointer makes the box flicker)
    property bool appsLinger: false
    property bool pinnedOpen: false     // opened by the Apps button / a command (pinFor), not by hovering the corner
    onOpenChanged: {
        if (open) { appsLinger = true; appsLingerT.stop() }
        else { pinnedOpen = false; appsLingerT.restart() }
    }
    Timer { id: appsLingerT; interval: 900; onTriggered: { appsWin.appsLinger = false; gc() } }
    // click-opened / pinned: a click anywhere outside closes it
    HyprlandFocusGrab {
        windows: [appsWin]
        active: appsWin.open && (root.appsClick || appsWin.pinnedOpen)
        onCleared: { aClose.stop(); appsWin.hovering = false; appsWin.blockUntil = Date.now() + 600 }
    }
    // fixed size: a resize re-sends enter / leave and made the box open and close by itself; the mask keeps it click-through
    implicitWidth: pal.boxW + pal.boxEdge + 30
    implicitHeight: 700
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    WlrLayershell.namespace: "island-apps"
    WlrLayershell.layer: WlrLayer.Overlay      // above everything, the bars too
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // same open / close behaviour as the utilities box in the opposite corner (hover or click, see Edge boxes)
    property bool hovering: false
    property bool zoneHover: false
    property bool panelHover: false
    property bool extHover: false      // the wake spot (ActivationZone) has the pointer
    function syncHover() { setHover(zoneHover || panelHover || extHover) }
    readonly property bool open: hovering
    readonly property real reveal: hovering ? 1 : 0
    property double blockUntil: 0
    function setHover(on) {
        if (on) { aClose.stop(); if (!root.appsClick && !root.fsQuiet && Date.now() >= blockUntil) hovering = true }
        else if (!root.appsClick || root.autoHide) { aClose.interval = 450; aClose.restart() }
    }
    function pinFor(ms) { hovering = true; pinnedOpen = true; aClose.interval = ms; aClose.restart() }
    // the Apps button again closes it
    function togglePin(ms) { if (open) { aClose.stop(); hovering = false; blockUntil = Date.now() + 600 } else pinFor(ms) }
    Timer { id: aClose; interval: 450; onTriggered: { appsWin.hovering = false; appsWin.blockUntil = Date.now() + 600 } }

    mask: Region { item: aZone }
    Item {
        id: aZone
        anchors.right: appsWin.atR ? parent.right : undefined
        anchors.left: appsWin.atR ? undefined : parent.left
        anchors.bottom: appsWin.atB ? parent.bottom : undefined
        anchors.top: appsWin.atB ? undefined : parent.top
        anchors.topMargin: appsWin.oSide ? appsWin.offY : (appsWin.open ? 0 : root.insT)
        anchors.leftMargin: appsWin.oVert ? appsWin.offX : (appsWin.open ? 0 : root.insL)
        anchors.rightMargin: appsWin.open ? 0 : root.insR
        anchors.bottomMargin: appsWin.open ? 0 : root.insB
        // a rail has the background-apps icon (BgPop): no corner spot for it
        width: appsWin.open ? bgPanel.width + pal.boxEdge + 30 : ((root.fsQuiet || root.railOn || root.boxZones.apps) ? 0 : (root.appsClick ? 32 : 12))
        height: appsWin.open ? bgPanel.height + pal.boxEdge + 30 : ((root.fsQuiet || root.railOn || root.boxZones.apps) ? 0 : (root.appsClick ? 32 : 12))
        HoverHandler { onHoveredChanged: { appsWin.zoneHover = hovered; appsWin.syncHover() } }
        Rectangle {
            visible: root.appsClick && !appsWin.open
            anchors.right: appsWin.atR ? parent.right : undefined
            anchors.left: appsWin.atR ? undefined : parent.left
            anchors.bottom: appsWin.atB ? parent.bottom : undefined
            anchors.top: appsWin.atB ? undefined : parent.top
            anchors.rightMargin: 4; anchors.leftMargin: 4; anchors.bottomMargin: 4; anchors.topMargin: 4
            width: 12; height: 12; radius: 6
            color: Qt.alpha(pal.accent, dotTap.pressed ? 0.85 : (dotHov.hovered ? 0.65 : 0.35))
            transform: PressShrink { pal: pal; area: dotTap }
            Behavior on color { ColorAnimation { duration: pal.dFast } }
        }
        Item {
            anchors.right: appsWin.atR ? parent.right : undefined
            anchors.left: appsWin.atR ? undefined : parent.left
            anchors.bottom: appsWin.atB ? parent.bottom : undefined
            anchors.top: appsWin.atB ? undefined : parent.top
            width: 32; height: 32
            HoverHandler { id: dotHov; enabled: root.appsClick }
            TapHandler {
                id: dotTap
                enabled: root.appsClick
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: { aClose.stop(); appsWin.hovering = !appsWin.hovering }
            }
        }
    }

    // apps alive in the background: a small dot on the corner while the box is closed (the box itself lists them)
    Item {
        visible: bgPanel.count > 0 && !appsWin.open && !root.railOn && root.opt.bgWhere === "corner"
        anchors.right: appsWin.atR ? parent.right : undefined
        anchors.left: appsWin.atR ? undefined : parent.left
        anchors.bottom: appsWin.atB ? parent.bottom : undefined
        anchors.top: appsWin.atB ? undefined : parent.top
        anchors.rightMargin: 6 + root.insR; anchors.leftMargin: 6 + (appsWin.oVert ? appsWin.offX : root.insL); anchors.bottomMargin: 6 + root.insB; anchors.topMargin: 6 + (appsWin.oSide ? appsWin.offY : root.insT)
        width: 11
        height: 11

        // soft glow ring
        Rectangle {
            anchors.fill: parent
            anchors.margins: -2
            radius: height / 2
            color: Qt.alpha(pal.accent, 0.28)
            visible: !root.lumenOn          // Lumen's pills are flat: no glow, no accent outline
        }

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Qt.alpha(pal.surface, 0.92)
            border.width: root.lumenOn ? 0 : 1.5
            border.color: Qt.alpha(pal.accent, 0.75)
        }

        Rectangle {
            anchors.centerIn: parent
            width: 5; height: 5; radius: 2.5
            color: pal.accent
        }
    }

    BgApps {
        id: bgPanel
        flat: root.lumenOn
        anchors.right: appsWin.atR ? parent.right : undefined
        anchors.left: appsWin.atR ? undefined : parent.left
        anchors.bottom: appsWin.atB ? parent.bottom : undefined
        anchors.top: appsWin.atB ? undefined : parent.top
        // border around the screen: flush with it (and flaring into it), emerging from under it
        anchors.rightMargin: root.frameOn ? root.frameT : pal.boxEdge; anchors.leftMargin: appsWin.oVert ? appsWin.offX : (root.frameOn ? root.frameT : pal.boxEdge)
        anchors.bottomMargin: root.frameOn ? root.frameT : pal.boxEdge
        anchors.topMargin: appsWin.oSide ? appsWin.offY : (appsWin.oVert ? (root.frameOn ? root.frameT : pal.boxTop) : (root.cornerOut ? root.frameT : pal.boxTop))
        joinH: root.frameOn ? (appsWin.oVert ? "" : (appsWin.atR ? "r" : "l")) : ""
        joinV: root.frameOn ? (appsWin.oSide ? "" : (appsWin.oVert ? (appsWin.atB ? "b" : "t") : (appsWin.atB ? "b" : (root.cornerOut ? "t" : "")))) : ""
        pal: appsWin.pal
        active: appsWin.open

        HoverHandler { onHoveredChanged: { appsWin.panelHover = hovered; appsWin.syncHover() } }

        property real slide: appsWin.reveal
        Behavior on slide { NumberAnimation { duration: appsWin.open ? pal.dSlow : pal.dClose; easing.type: Easing.BezierSpline; easing.bezierCurve: appsWin.open ? pal.curve : pal.curveClose } }
        opacity: root.frameOn ? 1 : appsWin.reveal
        visible: root.frameOn ? slide > 0.002 : opacity > 0.01
        scale: root.frameOn ? 1 : 0.97 + 0.03 * appsWin.reveal
        transform: Translate {
            x: (root.frameOn && !appsWin.oVert) ? (appsWin.atR ? 1 : -1) * (1 - bgPanel.slide) * (bgPanel.width + root.frameT + 30) : 0
            y: (appsWin.oVert ? root.frameOn : (root.cornerOut && !appsWin.oSide)) ? (appsWin.atB ? 1 : -1) * (1 - bgPanel.slide) * (bgPanel.height + root.frameT + 30) : 0
        }
        transformOrigin: appsWin.oSide ? (appsWin.atR ? Item.Right : Item.Left) : appsWin.oVert ? (appsWin.atB ? Item.Bottom : Item.Top)
                       : (appsWin.atB ? (appsWin.atR ? Item.BottomRight : Item.BottomLeft) : (appsWin.atR ? Item.TopRight : Item.TopLeft))
        Behavior on opacity { NumberAnimation { duration: pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
        Behavior on scale { NumberAnimation { duration: pal.dSlow; easing.type: Easing.BezierSpline; easing.bezierCurve: pal.curve } }
    }
}
