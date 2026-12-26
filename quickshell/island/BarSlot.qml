import QtQuick
import "BarLayout.js" as BL

// One place for one element on the custom bar (CustomBar.qml): it loads the element, gives it the room set in the bar builder and,
// on a rail with capsules, a soft capsule behind it. An element with nothing to show (no battery, no music bars, no running Focus ...)
// has no length and takes no room and no gap.
//   modelData  the instance key: "clock", or "clock#2" for a second clock (BarLayout.js)
//   bar    the CustomBar window      host   its bar body (it knows which component draws which element)
// The room set for a copy is its own: a padded element gains space around it, the music visualizer is handed `stretch` (px per side)
// and fills it with more, wider-spread bars.
Item {
    id: slot
    required property string modelData
    required property var bar
    required property var host

    readonly property string eid: BL.baseOf(modelData)                 // the catalog id behind the instance key
    readonly property real pad: BL.padOf(bar.lay, modelData)           // the space set around this copy in the builder
    readonly property real stretch: BL.stretchOf(bar.lay, modelData) * 2   // the extra length of this copy (the visualizer), both sides together
    readonly property bool noCapsule: !bar.islands && bar.rail && (eid === "logo" || eid === "power" || eid === "music")
    // room inside a capsule, in the bar's direction: Caelestia's capsules are roomy (12 px); the workspace dots are small and
    // already have their own spacing, so they get a little less
    readonly property real capP: ((bar.pills && !noCapsule) ? (bar.vert ? bar.rm.capPad : bar.rm.capPadH) : (bar.rail ? (bar.splitRail ? 2 : 4) : 0))
                                 - ((bar.pills && !noCapsule && eid === "workspaces") ? 3 : 0)
    readonly property var it: ld.item
    // first / last widget of its place (left, middle or right): the ends of a joined island
    readonly property var run: bar.lay.left.indexOf(modelData) >= 0 ? bar.lay.left : (bar.lay.center.indexOf(modelData) >= 0 ? bar.lay.center : bar.lay.right)
    readonly property bool runStart: run[0] === modelData
    readonly property bool runEnd: run[run.length - 1] === modelData
    // the element's length in the bar's direction (a left / right bar measures down, the others across)
    readonly property real along: (ld.status === Loader.Ready && it !== null) ? (bar.vert ? it.implicitHeight : it.implicitWidth) : 0

    visible: along > 0
    width: bar.vert ? bar.bt : along + (pad + capP) * 2
    height: bar.vert ? along + (pad + capP) * 2 : bar.bt

    // the capsule (a rail with "Capsules" on): barH + 8 thick (40 px at the normal size), a 4 px gutter to the rail's edge
    Rectangle {
        visible: slot.bar.pills && !slot.noCapsule
        readonly property real gutter: slot.bar.islands ? 0 : slot.bar.rm.gutter     // islands fill the bar's full thickness
        x: slot.bar.vert ? gutter : 0
        y: slot.bar.vert ? 0 : gutter
        width: slot.bar.vert ? slot.width - gutter * 2 : slot.width
        height: slot.bar.vert ? slot.height : slot.height - gutter * 2
        readonly property real full: Math.min(width, height) / 2
        readonly property real inner: slot.bar.joined ? 6 : full         // the side that touches a neighbour
        topLeftRadius: slot.runStart ? full : inner
        bottomLeftRadius: topLeftRadius
        topRightRadius: slot.runEnd ? full : inner
        bottomRightRadius: topRightRadius
        color: slot.bar.islands ? slot.host.fillCol : Qt.alpha(slot.bar.ac, slot.bar.pal.light ? 0.09 : 0.10)
        border.width: slot.bar.pal.calm ? 0 : 1
        border.color: Qt.alpha(slot.bar.pal.text, 0.05)
    }

    Loader {
        id: ld
        x: slot.bar.vert ? Math.round((slot.width - width) / 2) : slot.pad + slot.capP
        y: slot.bar.vert ? slot.pad + slot.capP : Math.round((slot.height - height) / 2)
        sourceComponent: slot.host.comp(slot.eid)
        // an element that can grow (the music visualizer) declares `stretch`; it follows this copy's own number
        onLoaded: if (item && item.stretch !== undefined) item.stretch = Qt.binding(function () { return slot.stretch })
    }
}
