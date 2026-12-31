import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

// Settings custom leaf "liveWalls": pick the live wallpaper. The Halcyon sky first, then your videos / GIFs from ~/Pictures/Wallpapers/live
// (or ~/Pictures/Live), listed with thumbnails by scripts/live-wallpapers.sh. A click picks it and switches the live wallpaper on;
// Super + Alt + W switches it on and off. `root` is the Settings scope.
ColumnLayout {
    id: lw
    property bool helpOpen: false
    property var root
    width: parent ? parent.width : 0
    spacing: 10
    readonly property string script: Quickshell.env("HOME") + "/.config/Halcyon/quickshell/island/scripts/live-wallpapers.sh"
    readonly property bool on: root.opt.deskLive === "on" || root.opt.deskLive === "sky"
    readonly property string pick: root.opt.deskLivePick || "sky"
    property var files: []
    property bool loading: true
    function pickIt(p) {
        root.change("opt:deskLivePick", p)
        if (!on) root.change("opt:deskLive", "on")
    }

    Process {
        id: listProc
        running: true
        command: ["bash", lw.script, "list"]
        stdout: StdioCollector { onStreamFinished: { try { lw.files = JSON.parse(text) } catch (e) { lw.files = [] } lw.loading = false } }
    }

    Flickable {
        Layout.fillWidth: true
        Layout.preferredHeight: 92
        contentWidth: tiles.width
        contentHeight: height
        clip: true
        RubberBand { pal: lw.root.pal }
        flickableDirection: Flickable.HorizontalFlick
        Row {
            id: tiles
            spacing: 14
            Repeater {
                model: [{ path: "sky", name: "Halcyon sky", thumb: "" }].concat(lw.files)
                delegate: Rectangle {
                    id: tile
                    required property var modelData
                    readonly property bool now: lw.on && lw.pick === tile.modelData.path
                    width: 140; height: 86; radius: 12
                    color: lw.root.pal.surface
                    border.width: tile.now ? 2 : 1
                    border.color: tile.now ? lw.root.pal.accent : lw.root.pal.line
                    clip: true
                    // the sky: a tiny still of it (dark stage, accent glow, the sparkle)
                    Rectangle {
                        visible: tile.modelData.path === "sky"
                        anchors.fill: parent; anchors.margins: 4; radius: tile.radius - anchors.margins
                        gradient: Gradient {
                            GradientStop { position: 0; color: Qt.tint(lw.root.pal.bg, Qt.alpha(lw.root.pal.accent, 0.18)) }
                            GradientStop { position: 1; color: lw.root.pal.bg }
                        }
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; anchors.verticalCenterOffset: -6; text: "✦"; color: lw.root.pal.text; font.pixelSize: 26 }
                    }
                    ClippingRectangle {
                        visible: tile.modelData.thumb !== ""
                        anchors.fill: parent; anchors.margins: 4
                        radius: tile.radius - anchors.margins
                        color: "transparent"
                        Skeleton { pal: lw.root.pal; anchors.fill: parent; loading: liveThumb.status === Image.Loading }
                        Image {
                            id: liveThumb
                            anchors.fill: parent
                            source: tile.modelData.thumb !== "" ? "file://" + tile.modelData.thumb : ""
                            sourceSize.width: 280; sourceSize.height: 170
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                        }
                    }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        visible: tile.modelData.path !== "sky" && tile.modelData.thumb === ""
                        anchors.centerIn: parent; anchors.verticalCenterOffset: -6
                        text: String.fromCodePoint(0xF0567); color: lw.root.pal.muted; font.family: lw.root.pal.font; font.pixelSize: 22
                    }
                    Rectangle {
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 4 }
                        height: 20; radius: tile.radius - anchors.margins
                        color: Qt.alpha("black", 0.45)
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                            verticalAlignment: Text.AlignVCenter
                            text: tile.modelData.name; elide: Text.ElideRight
                            color: "white"; font.family: lw.root.pal.uiFont; font.pixelSize: 12
                        }
                    }
                    Rectangle {
                        visible: tile.now
                        anchors { right: parent.right; top: parent.top; margins: 6 }
                        width: 18; height: 18; radius: 9; color: lw.root.pal.accent
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; text: "✓"; color: lw.root.pal.bg; font.pixelSize: 12; font.weight: Font.DemiBold }
                    }
                    transform: PressShrink { pal: lw.root.pal; area: pressMa }
                    PressTint { pal: lw.root.pal; area: pressMa }
                    MouseArea { id: pressMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: lw.pickIt(tile.modelData.path) }
                }
            }
        }
    }
    ActionRow {
        Layout.fillWidth: true
        gap: 8
        pal: lw.root.pal
        controls: [
            ActionChip { pal: lw.root.pal; glyph: String.fromCodePoint(0xF0450); label: "Look again"; busy: listProc.running; enabled: !busy; onClicked: { lw.loading = true; listProc.running = true } },
            ActionChip { pal: lw.root.pal; glyph: String.fromCodePoint(0xF0770); label: "Open live folder"
                onClicked: { lw.root.hide(); Quickshell.execDetached(["sh", "-c", "d=$(bash \"$0\" dirs | head -n1) && xdg-open \"$d\"", lw.script]) } },
            Chip { pal: lw.root.pal; label: lw.helpOpen ? "How it works  \u25b4" : "How it works  \u25be"; on: lw.helpOpen; onClicked: lw.helpOpen = !lw.helpOpen }
        ]
    }
    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        Layout.fillWidth: true
        visible: lw.loading || lw.files.length === 0 || !lw.helpOpen
        text: lw.loading ? "Looking for live wallpapers\u2026"
            : (lw.files.length === 0 ? "Put videos or GIFs in ~/Pictures/Wallpapers/live and press Look again." : "Click one to use it.")
        color: lw.root.pal.muted; font.family: lw.root.pal.uiFont; font.pixelSize: 12; wrapMode: Text.WordWrap
    }
    SetFold {
        pal: lw.root.pal
        open: lw.helpOpen
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            Layout.fillWidth: true
            text: "Put videos (.mp4 .webm .mkv .mov) or GIFs in ~/Pictures/Wallpapers/live (or ~/Pictures/Live) and press Look again. Super + Alt + W switches the live wallpaper on and off. Videos play without sound and pause whenever the desktop is hidden."
            color: lw.root.pal.muted; font.family: lw.root.pal.uiFont; font.pixelSize: 12; wrapMode: Text.WordWrap
        }
    }
}
