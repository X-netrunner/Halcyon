import QtQuick
import QtQuick.Layouts

// The big Halcyon card in the Version Center.
Rectangle {
    property var vc
    id: hero
    property var comp
    signal clicked()                        // a click on the card itself (not on something in it): the options
    readonly property bool greyed: comp.state === "not-chosen" || comp.state === "missing"
    readonly property var lst: vc.lists[comp.id] || null
    readonly property var res: vc.resFor(comp.id)
    readonly property bool mine: vc.isBusyFor(comp.id)
    // narrower than the carousel, full height
    readonly property real pad: 20
    readonly property bool hovered: tilt.hovered
    radius: vc.pal.rXl
    color: Qt.tint(Qt.alpha(vc.pal.surface, 1), vc.pal.fill)      // solid: the side cards sit behind this one and must not show through
    border.width: 1
    border.color: mine ? Qt.alpha(vc.pal.accent, 0.5) : vc.pal.lineSoft
    Behavior on border.color { ColorAnimation { duration: vc.pal.dMed } }
    // no clip here: the shadow below the card reaches outside it (the Flickable inside clips its own content)
    // the whole panel tips like a card lifted on one side: the side under the pointer comes up, the far side stays low (it does not grow)
    HoverTilt { id: tilt; pal: vc.pal; lean: 10 }
    // a card on a table: a soft shadow below it at rest, deeper and lower while one side is lifted
    Shadow {
        tint: vc.pal.accent
        visible: vc.pal.boxShadow
        z: -1
        anchors.fill: parent
        radius: hero.radius
        spread: 14
        drop: 5 + 5 * tilt.t
        strength: 0.016 + 0.014 * tilt.t
    }
    z: tilt.t > 0.01 ? 2 : 0
    transform: Matrix4x4 { matrix: tilt.matrix }

    Flickable {
        id: hf
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: heroCol.height + 2 * hero.pad
        RubberBand { pal: vc.pal }

        Rectangle { width: hf.width; height: hf.contentHeight; color: Qt.alpha(vc.pal.accent, pressMa.pressed ? 0.18 : 0) }
        MouseArea { id: pressMa; hoverEnabled: true; width: hf.width; height: hf.contentHeight; cursorShape: Qt.PointingHandCursor; onClicked: hero.clicked() }

        ColumnLayout {
            id: heroCol
            x: hero.pad
            y: hero.pad
            width: hf.width - 2 * hero.pad
            height: Math.max(implicitHeight, hf.height - 2 * hero.pad)
            spacing: 16

            RowLayout {
                Layout.fillWidth: true
                HalMark { visible: hero.comp.id === "halcyon"; pal: vc.pal; size: 44; Layout.alignment: Qt.AlignTop }
                Text { visible: hero.comp.id !== "halcyon"; text: String.fromCodePoint(vc.iconFor(hero.comp.id)); color: vc.pal.accent; font.family: vc.pal.mono; font.pixelSize: 38; renderType: Text.QtRendering }
                Item { Layout.fillWidth: true }
                Text { text: String.fromCodePoint(0xF0493); color: hero.hovered ? vc.pal.text : vc.pal.muted; font.family: vc.pal.mono; font.pixelSize: 18; renderType: Text.QtRendering; Layout.alignment: Qt.AlignTop
                    Behavior on color { ColorAnimation { duration: vc.pal.dFast } } }
            }
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                Layout.fillWidth: true
                text: hero.comp.name
                elide: Text.ElideRight
                color: vc.pal.text
                font.family: vc.pal.uiFont
                font.pixelSize: Math.round(Math.max(22, Math.min(28, hf.width * 0.055)))
                font.weight: Font.Medium
            }
            Flow {
                Layout.fillWidth: true
                spacing: 8
                VersionBadge { pal: vc.pal; label: vc.stateText(hero.comp); tone: vc.stateColor(hero.comp); dot: hero.comp.state === "up-to-date" || hero.comp.state === "behind"; fs: vc.pal.tBody + 1; hgt: 32 }
                VersionBadge { pal: vc.pal; visible: vc.tagOf(hero.comp) !== ""; label: vc.tagOf(hero.comp); tone: vc.pal.muted; fs: vc.pal.tBody; hgt: 26 }
                VersionBadge { pal: vc.pal; visible: !!hero.comp.pinned; label: hero.comp.pinned ? "pinned " + hero.comp.pinned.short : ""; tone: vc.pal.accent; fs: vc.pal.tBody; hgt: 26 }
                VersionBadge { pal: vc.pal; visible: hero.comp.dirty; label: "local changes"; tone: vc.pal.muted; fs: vc.pal.tBody; hgt: 26 }
            }

            GridLayout {
                visible: !hero.greyed
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 12
                rowSpacing: 12
                VersionTile { pal: vc.pal; idx: 0; label: "Installed"; mono: true; value: hero.comp.installed ? hero.comp.installed.short : "unknown"; sub: hero.comp.installed ? vc.fmtDate(hero.comp.installed.date) : "" }
                VersionTile { pal: vc.pal; idx: 1; label: "Latest on main"; mono: !!hero.comp.latest; value: hero.comp.latest ? hero.comp.latest.short : "not checked"; sub: hero.comp.latest ? vc.fmtDate(hero.comp.latest.date) : "press Check now when ready" }
            }

            // how far the installed version is from the newest (flat; the whole card tilts)
            Item {
                id: lagBox
                visible: !hero.greyed
                Layout.fillWidth: true
                implicitHeight: lagCol.implicitHeight
                ColumnLayout {
                    id: lagCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    spacing: 8
                    RowLayout {
                        Layout.fillWidth: true
                        VersionText { pal: vc.pal; kind: "small"; text: "Installed" }
                        Item { Layout.fillWidth: true }
                        VersionText { pal: vc.pal; kind: "small"; text: "Latest" }
                    }
                    Item {
                        id: track
                        Layout.fillWidth: true
                        implicitHeight: 16
                        property real shown: 0
                        Component.onCompleted: shownT.start()
                        Timer { id: shownT; interval: 260; onTriggered: track.shown = 1 }      // after the card has landed, the bar runs out to where it belongs
                        property real pos: vc.lagPos(hero.comp) * shown
                        Behavior on pos { NumberAnimation { duration: vc.pal.dSlow; easing.type: Easing.BezierSpline; easing.bezierCurve: vc.pal.curveSoft } }
                        Rectangle { y: 5; width: track.width; height: 6; radius: 3; color: vc.pal.fillHover }
                        Rectangle {
                            y: 5
                            width: Math.max(6, track.width * track.pos)
                            height: 6
                            radius: 3
                            color: vc.pal.accent          // one flat colour, no gradient
                        }
                        // a soft ring around the knob while something is waiting to be installed
                        Rectangle {
                            id: ping
                            readonly property real kx: Math.min(track.width - 16, Math.max(0, track.width * track.pos - 8))
                            visible: hero.comp.state === "behind" && vc.pal.motion > 0.3
                            x: kx; width: 16; height: 16; radius: 8
                            color: "transparent"
                            border.width: 2
                            border.color: vc.pal.accent
                            property real k: 0
                            scale: 1 + 0.9 * k
                            opacity: 0.55 * (1 - k)
                            NumberAnimation on k { running: ping.visible && vc.open; loops: Animation.Infinite; from: 0; to: 1; duration: 1500; easing.type: Easing.OutCubic }
                        }
                        Rectangle {
                            x: Math.min(track.width - 16, Math.max(0, track.width * track.pos - 8))
                            width: 16
                            height: 16
                            radius: 8
                            color: vc.pal.bg
                            border.width: 2
                            border.color: vc.pal.accent
                        }
                    }
                }
            }

            VersionText {
                pal: vc.pal; kind: "small"
                visible: hero.greyed || hero.comp.state === "pacman"
                Layout.fillWidth: true; wrapMode: Text.WordWrap; elide: Text.ElideNone
                text: hero.greyed ? "Not installed. Click the card to install it." : "This one came from a pacman package, so pacman looks after it."
            }

            VersionLog { vc: hero.vc; comp: hero.comp; lst: hero.lst; res: hero.res; mine: hero.mine }

            // everything that is worth knowing about the repository and the copy on this machine
            ColumnLayout {
                visible: !hero.greyed || !!hero.comp.repo
                Layout.fillWidth: true
                spacing: 7
                readonly property var rp: hero.comp.repo || ({})
                readonly property var ins: hero.comp.installed || null
                readonly property var lat: hero.comp.latest || null
                VersionText { pal: vc.pal; kind: "label"; text: "Repository" }
                VersionFact { pal: vc.pal; label: "Name"; value: parent.rp.slug || ""; mono: true; tone: vc.pal.accent }
                VersionFact { pal: vc.pal; label: "Address"; value: parent.rp.url || ""; mono: true }
                VersionFact { pal: vc.pal; label: "Branch"; value: parent.rp.branch || "" }
                VersionFact { pal: vc.pal; label: "Commits"; value: parent.rp.commits !== undefined ? String(parent.rp.commits) : "" }
                VersionFact { pal: vc.pal; label: "Contributors"; value: parent.rp.contributors !== undefined ? String(parent.rp.contributors) : "" }
                VersionFact { pal: vc.pal; label: "Tags"; value: parent.rp.tags !== undefined ? (parent.rp.tags === 0 ? "none yet" : parent.rp.tags + (parent.rp.latest_tag ? "  ·  newest " + parent.rp.latest_tag : "")) : "" }
                VersionFact { pal: vc.pal; label: "First commit"; value: parent.rp.first ? vc.fmtDate(parent.rp.first) : "" }

                VersionText { pal: vc.pal; kind: "label"; visible: !!parent.ins && !!parent.ins.subject; text: "Installed commit" }
                VersionFact { pal: vc.pal; label: "Message"; value: parent.ins ? (parent.ins.subject || "") : "" }
                VersionFact { pal: vc.pal; label: "Author"; value: parent.ins ? (parent.ins.author || "") : "" }
                VersionFact { pal: vc.pal; label: "Made"; value: parent.ins ? vc.fmtDate(parent.ins.date) : "" }
                VersionFact { pal: vc.pal; label: "Age"; value: vc.ageText(hero.comp) }

                VersionText { pal: vc.pal; kind: "label"; visible: !!parent.lat && !!parent.lat.subject; text: "Newest on main" }
                VersionFact { pal: vc.pal; label: "Message"; value: parent.lat ? (parent.lat.subject || "") : "" }
                VersionFact { pal: vc.pal; label: "Author"; value: parent.lat ? (parent.lat.author || "") : "" }
                VersionFact { pal: vc.pal; label: "Made"; value: parent.lat ? vc.fmtDate(parent.lat.date) : "" }

                VersionText { pal: vc.pal; kind: "label"; visible: !hero.greyed; text: "On this machine" }
                VersionFact { pal: vc.pal; label: "Installed as"; value: hero.greyed ? "" : (hero.comp.state === "pacman" ? "pacman package" : (hero.comp.source === "git" ? "git checkout" : (hero.comp.source === "copy" ? "copied files" : "")) ) }
                VersionFact { pal: vc.pal; label: "Admin password"; value: hero.greyed ? "" : (hero.comp.needs_root ? "needed to update" : "not needed") }
                VersionFact { pal: vc.pal; label: "Pinned at"; value: hero.comp.pinned ? hero.comp.pinned.short : "" ; mono: true }
                VersionFact { pal: vc.pal; label: "Local changes"; value: hero.comp.edited_files ? hero.comp.edited_files + (hero.comp.edited_files === 1 ? " file" : " files") : (hero.comp.dirty ? "yes" : "") }
                VersionFact { pal: vc.pal; label: "Roll back to"; value: hero.comp.previous ? hero.comp.previous.short : (hero.greyed ? "" : "no earlier version kept"); mono: !!hero.comp.previous }
                VersionFact { pal: vc.pal; label: "Last checked"; value: hero.greyed ? "" : vc.ago(hero.comp.checked || vc.checked) }
            }
            VersionText { pal: vc.pal; kind: "small"; visible: !hero.greyed && hero.comp.state !== "pacman"; Layout.fillWidth: true; text: "Click the card for every commit and tag." }
            Item { Layout.fillHeight: true; Layout.minimumHeight: 0 }
        }
    }
}
