import QtQuick

// A row of actions that stays on one line. What does not fit waits behind "More".
//   actions: [{ text, on, ... }, ...]   picked(i): a button was clicked
//   button:  the button to draw; it reads parent.action (default: a small Chip)
Item {
    id: r
    property var pal
    property var actions: []
    property list<Item> controls
    property bool open: false
    property alias topPadding: flow.topPadding
    property int gap: 6
    property Component button: Component {
        Chip { pal: r.pal; label: parent.action.text; on: parent.action.on === true; maxLabel: 110; padX: 11; implicitHeight: 26 }
    }
    signal picked(int index)

    // widths are read from unseen copies, so hiding a button never changes the answer
    readonly property int fits: {
        var w = [], total = -gap, i
        for (i = 0; i < (controls.length || probe.count); i++) {
            var c = controls.length ? controls[i] : probe.itemAt(i)
            if (!c) return probe.count
            if (controls.length && c.offered === false) w.push(0)
            else { w.push(c.implicitWidth + gap); total += c.implicitWidth + gap }
        }
        if (total <= width) return w.length
        var used = moreProbe.implicitWidth, n = 0
        while (n < w.length && used + w[n] <= width) used += w[n++]
        return n
    }
    implicitHeight: flow.implicitHeight

    Item {
        visible: false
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
            model: r.controls.length
            delegate: Item {
                id: slot
                required property int index
                readonly property Item control: r.controls[index]
                readonly property bool shown: control.offered !== false && (r.open || index < r.fits)
                enabled: shown
                opacity: shown ? 1 : 0
                width: shown ? control.width : 0
                height: shown ? control.height : 0
                Component.onCompleted: control.parent = slot
            }
        }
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
            visible: r.fits < (r.controls.length || r.actions.length)
            sourceComponent: r.button
            onLoaded: item.clicked.connect(() => r.open = !r.open)
        }
    }
}
