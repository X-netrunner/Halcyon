import QtQuick

// A row of actions that stays on one line. What does not fit waits behind "More".
//   actions: [{ text, on, ... }, ...]   picked(i): a button was clicked
//   button:  the button to draw; it reads parent.action (default: a small Chip)
Item {
    id: r
    property var pal
    property var actions: []
    property bool open: false
    property int gap: 6
    property Component button: Component {
        Chip { pal: r.pal; label: parent.action.text; on: parent.action.on === true; maxLabel: 110; padX: 11; implicitHeight: 26 }
    }
    signal picked(int index)

    // widths are read from unseen copies, so hiding a button never changes the answer
    readonly property int fits: {
        var w = [], total = -gap, i
        for (i = 0; i < probe.count; i++) {
            var c = probe.itemAt(i)
            if (!c) return probe.count
            w.push(c.implicitWidth); total += c.implicitWidth + gap
        }
        if (total <= width) return w.length
        var used = moreProbe.implicitWidth, n = 0
        while (n < w.length && used + w[n] + gap <= width) used += w[n++] + gap
        return Math.max(1, n)
    }
    implicitHeight: flow.implicitHeight

    Item {
        opacity: 0
        enabled: false
        Repeater {
            id: probe
            model: r.actions
            delegate: Loader { required property var modelData; property var action: modelData; sourceComponent: r.button }
        }
        Loader { id: moreProbe; property var action: ({ text: "More" }); sourceComponent: r.button }
    }
    Flow {
        id: flow
        width: r.width
        spacing: r.gap
        Repeater {
            model: r.actions
            delegate: Loader {
                required property var modelData
                required property int index
                property var action: modelData
                visible: r.open || index < r.fits
                sourceComponent: r.button
                onLoaded: item.clicked.connect(() => r.picked(index))
            }
        }
        Loader {
            property var action: ({ text: r.open ? "Less" : "More" })
            visible: r.fits < r.actions.length
            sourceComponent: r.button
            onLoaded: item.clicked.connect(() => r.open = !r.open)
        }
    }
}
