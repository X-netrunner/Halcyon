import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

Item {
    id: root
    property var pal
    property var player: null
    signal openMusic(string tab)                 // the Lyrics / Queue chips: the lyrics and queue panel (MusicMenu.qml) opens on that tab
    readonly property bool has: player !== null && player !== undefined
    readonly property real frac: (has && player.length > 0) ? Math.min(1, player.position / player.length) : 0

    readonly property string icoPlay: String.fromCodePoint(0xF040A)
    readonly property string icoPause: String.fromCodePoint(0xF03E4)
    readonly property string icoNext: String.fromCodePoint(0xF04AD)
    readonly property string icoPrev: String.fromCodePoint(0xF04AE)

    function fmt(s) {
        if (!isFinite(s) || s < 0) return "0:00"
        var m = Math.floor(s / 60), r = Math.floor(s % 60)
        return m + ":" + (r < 10 ? "0" : "") + r
    }

    Timer {
        interval: 500
        repeat: true
        running: root.has && root.player.isPlaying && root.visible
        onTriggered: root.player.positionChanged()
    }

    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        anchors.centerIn: parent
        visible: !root.has
        text: "Nothing playing"
        color: root.pal.muted
        font.family: root.pal.uiFont
        font.pixelSize: root.pal.tTitle
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 24
        anchors.leftMargin: 32
        anchors.rightMargin: 32
        spacing: 24
        visible: root.has

        ClippingRectangle {
            Layout.preferredWidth: 104
            Layout.preferredHeight: 104
            Layout.alignment: Qt.AlignVCenter
            radius: 20
            color: root.pal.surface
            RevealImage {
                pal: root.pal
                anchors.fill: parent
                source: root.has ? root.player.trackArtUrl : ""
                sourceSize: Qt.size(208, 208)      // shown at 104 px: decode at 2x, not at the cover's own size
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 2

            ScrollText {             // hover: a long song title slides by
                Layout.fillWidth: true
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    text: root.has ? (root.player.trackTitle || "Unknown") : ""
                    color: root.pal.text
                    font.family: root.pal.uiFont
                    font.pixelSize: 17
                    font.weight: Font.Medium
                }
            }
            // the artist, and two small chips that open the lyrics / queue panel (MusicMenu.qml)
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    Layout.fillWidth: true
                    text: root.has ? (root.player.trackArtist || "") : ""
                    elide: Text.ElideRight
                    color: root.pal.muted
                    font.family: root.pal.uiFont
                    font.pixelSize: root.pal.tBody
                }
                ActionChip {
                    pal: root.pal
                    label: "Lyrics"
                    implicitHeight: 24
                    onClicked: root.openMusic("lyrics")
                }
                ActionChip {
                    pal: root.pal
                    label: "Queue"
                    implicitHeight: 24
                    onClicked: root.openMusic("queue")
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 18
                Layout.topMargin: 8
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: seekMa.pressed ? 8 : (seekMa.containsMouse && seekMa.enabled ? 7 : 5)
                    radius: height / 2
                    color: seekMa.pressed ? root.pal.fillHover : root.pal.surface
                    Behavior on height { NumberAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                    Behavior on color { ColorAnimation { duration: root.pal.dFast } }
                    Rectangle {
                        width: parent.width * root.frac
                        height: parent.height
                        radius: parent.radius
                        color: root.pal.accent
                        Behavior on width { NumberAnimation { duration: 480; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.88, 0.34, 1, 1, 1] } }
                    }
                }
                MouseArea {
                    id: seekMa
                    anchors.fill: parent
                    anchors.topMargin: -7; anchors.bottomMargin: -7
                    hoverEnabled: true
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    enabled: root.has && root.player.canSeek && root.player.lengthSupported
                    onClicked: m => root.player.position = (m.x / width) * root.player.length
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 4
                Text { font.features: ({ "zero": 1 }); font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    text: root.has ? root.fmt(root.player.position) : ""
                    color: root.pal.muted
                    font.family: root.pal.uiFont
                    font.pixelSize: root.pal.tCap
                }
                Item { Layout.fillWidth: true }
                RoundBtn {
                    pal: root.pal; size: 30; glyph: root.icoPrev
                    enabledBtn: root.has && root.player.canGoPrevious
                    onClicked: root.player.previous()
                }
                RoundBtn {
                    pal: root.pal; size: 40; primary: true
                    glyph: root.has && root.player.isPlaying ? root.icoPause : root.icoPlay
                    enabledBtn: root.has && root.player.canTogglePlaying
                    onClicked: root.player.togglePlaying()
                }
                RoundBtn {
                    pal: root.pal; size: 30; glyph: root.icoNext
                    enabledBtn: root.has && root.player.canGoNext
                    onClicked: root.player.next()
                }
                Item { Layout.fillWidth: true }
                Text { font.features: ({ "zero": 1 }); font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    text: root.has ? root.fmt(root.player.length) : ""
                    color: root.pal.muted
                    font.family: root.pal.uiFont
                    font.pixelSize: root.pal.tCap
                }
            }
        }
    }
}
