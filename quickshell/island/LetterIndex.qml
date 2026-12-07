import QtQuick

// The thin letter strip beside the A-Z list: click or drag along it to jump to a letter. Only letters that have apps are listed;
// when they do not all fit, every other label is left out (every letter is still reachable).
Item {
    id: ix
    property var pal
    property var letters: []           // [{ letter }] in order (LauncherLogic.pack().letters)
    property string current: ""        // the letter the selection sits in
    signal picked(string letter)

    readonly property int n: letters.length
    readonly property real step: n > 0 ? height / n : 0
    readonly property int every: step >= 13 ? 1 : Math.ceil(13 / Math.max(1, step))
    property string last: ""

    Repeater {
        model: ix.letters
        delegate: LText {
            required property var modelData
            required property int index
            readonly property bool shown: index % ix.every === 0 || modelData.letter === ix.current
            visible: shown
            pal: ix.pal
            width: ix.width
            height: Math.round(ix.pal.tCap + 2)
            y: Math.round(index * ix.step + (ix.step - height) / 2)
            text: modelData.letter
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: ix.pal.tCap - 1
            font.weight: modelData.letter === ix.current ? Font.Medium : Font.Normal
            color: modelData.letter === ix.current ? ix.pal.accent : ix.pal.muted
            Behavior on color { ColorAnimation { duration: ix.pal.dFast } }
        }
    }

    function pick(y) {
        if (n === 0) return
        var i = Math.max(0, Math.min(n - 1, Math.floor(y / step)))
        var l = letters[i].letter
        if (l !== last) { last = l; picked(l) }
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        onPressed: m => { ix.last = ""; ix.pick(m.y) }
        onPositionChanged: m => { if (pressed) ix.pick(m.y) }
        onReleased: ix.last = ""
    }
}
