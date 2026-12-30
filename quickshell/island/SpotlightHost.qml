import QtQuick
import Quickshell
import Quickshell.Wayland
import "GlassThemes.js" as GT
import "Greys.js" as Greys

// The "Glass search" launcher (Settings > Keyboard & launcher > Launcher style > Glass search).
//
// Super (or >, the launcher gesture ...) opens ONE search pill in the upper part of the screen and nothing else: no list, no hints, no
// grid. Everything else on the screen is dimmed and blurred behind it (a full-screen layer whose namespace "island-spotlight" has a blur
// rule in hyprland/rules.lua; with blur off, Low resource use, it is a plain dim). Typing makes the suggestions appear under the pill (the
// same ranking, commands (>), calculator (=), timers, >ask and >do as the other styles: Launcher.qml with style "glass");
// Enter opens the first one, Up / Down / Tab move, Esc or a click outside closes.
//
// This window exists only while open (a LazyLoader), so it costs nothing at rest. The Spotlight list stays in the island
// (shell.qml) and is untouched. The look of the card, the pill and the rows is in GlassThemes.js (Haze).
Scope {
    id: root
    property var pal
    readonly property var th: GT.get()          // the look: GlassThemes.js (Haze)
    property bool open: false
    property real speedK: 1
    property string runningGame: ""
    property bool firewallInstalled: false
    property bool antivirusInstalled: false
    property string pendingQ: ""               // text to put in the pill when it opens (">game " for >games)
    property var opt: ({})                     // shell.qml's opt (the launcher reads its pins, view and icon size from it)
    signal commandRequested(string cmdId)
    signal setOptRequested(string key, var value)     // a choice of the launcher's gear / pins: shell.qml saves it (setOpt)

    function show(q) { pendingQ = q || ""; open = true }
    function hide() { open = false }
    function toggle() { if (open) hide(); else show("") }

    property bool linger: false                // keeps the window for the fade-out
    onOpenChanged: if (!open) { linger = true; lingerT.restart() }
    Timer { id: lingerT; interval: 420; onTriggered: root.linger = false }

    LazyLoader {
        active: root.open || root.linger
        PanelWindow {
            id: win
            visible: true
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "island-spotlight"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Item {
                id: stage
                anchors.fill: parent
                property bool ready: false
                readonly property real target: (ready && root.open) ? 1 : 0
                property real reveal: 0
                onTargetChanged: reveal = target
                Behavior on reveal { NumberAnimation { duration: root.open ? Math.max(80, Math.round(root.pal.dMed * root.speedK)) : 180; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                Component.onCompleted: { ready = true }

                // the dim: with blur on, the compositor frosts everything behind this layer (the rule needs the body above its threshold)
                Rectangle {
                    anchors.fill: parent
                    color: Qt.alpha(Qt.tint(root.pal.bg, Qt.alpha(root.pal.accent, root.th.dimAccent)), root.th.dim)
                    opacity: stage.reveal
                }
                MouseArea { anchors.fill: parent; onClicked: root.hide() }

                // theme "glow": soft rings of the accent just outside the card (they follow its size)
                Repeater {
                    model: root.th.border === "glow" ? [{ m: 3, a: 0.22 }, { m: 7, a: 0.10 }, { m: 12, a: 0.045 }] : []
                    Rectangle {
                        required property var modelData
                        x: card.x - modelData.m
                        y: card.y - modelData.m
                        width: card.width + 2 * modelData.m
                        height: card.height + 2 * modelData.m
                        radius: card.radius + modelData.m
                        color: "transparent"
                        border.width: 3
                        border.color: Qt.alpha(root.pal.accent, modelData.a)
                        opacity: stage.reveal
                    }
                }

                Glass {
                    id: card
                    pal: root.pal
                    shadow: false       // the soft shadow was only ever hidden by the old square clip; with it gone it was too much around the launcher
                    width: launcher.wantedWidth
                    // the card follows the list's height like a curtain; the launcher inside is already at its final size
                    height: launcher.wantedHeight
                    Behavior on height { NumberAnimation { duration: Math.max(60, Math.round(root.pal.dMed * 0.7 * root.speedK)); easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                    // a bigger icon size makes the grid, and so the card, wider
                    Behavior on width { NumberAnimation { duration: Math.max(60, Math.round(root.pal.dMed * 0.7 * root.speedK)); easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Math.round(stage.height * root.th.top) + (1 - stage.reveal) * -14
                    radius: root.th.radius
                    opacityBody: root.pal.solid ? 1 : root.th.bodyAlpha
                    tint: Qt.alpha(root.pal.accent, root.th.bodyAccent)
                    border.color: root.pal.calm ? root.pal.line : Qt.alpha(root.pal.accent, 0.40)
                    opacity: stage.reveal
                    // no `clip: true` here: a square clip cut the card's soft shadow at the card's square bounds, which showed as a dark
                    // square box around the round corners. The launcher is cut by a rounded clip (RoundClip) instead.
                    MouseArea { anchors.fill: parent; onPressed: m => { m.accepted = true } }

                    // an accent wash from the top of the card (theme "wash")
                    Rectangle {
                        visible: root.th.wash > 0
                        anchors.fill: parent
                        radius: card.radius
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Qt.alpha(root.pal.accent, root.th.wash) }
                            GradientStop { position: 0.75; color: Qt.alpha(root.pal.accent, 0) }
                        }
                    }
                    // the edge: neutral hairline (drawn by Glass itself) | accent | light | glow
                    Rectangle {
                        visible: root.th.border !== "hair"
                        anchors.fill: parent
                        radius: card.radius
                        color: "transparent"
                        border.width: 1
                        border.color: root.th.border === "light" ? Qt.alpha(Greys.white, root.pal.light ? 0.9 : root.th.borderA) : Qt.alpha(root.pal.accent, root.th.borderA)
                    }

                    RoundClip {
                        anchors.fill: parent
                        topRadius: card.radius
                        bottomRadius: card.radius
                        Launcher {
                            id: launcher
                            x: root.th.pad
                            y: root.th.pad
                            width: launcher.wantedWidth - 2 * root.th.pad
                            height: launcher.wantedHeight - 2 * root.th.pad
                            pal: root.pal
                            style: "glass"
                            runningGame: root.runningGame
                            firewallInstalled: root.firewallInstalled
                            antivirusInstalled: root.antivirusInstalled
                            speedK: root.speedK
                            pendingQuery: root.pendingQ
                            opt: root.opt
                            // switched on once the window is up, so the launcher runs its usual opening (clears the pill, takes the keyboard)
                            active: stage.ready && root.open
                            onCloseRequested: root.hide()
                            onCommandRequested: c => root.commandRequested(c)
                            onSetOptRequested: (k, v) => root.setOptRequested(k, v)
                        }
                    }
                }
            }
        }
    }
}
