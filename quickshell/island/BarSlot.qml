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
    readonly property bool noCapsule: bar.rail && (eid === "logo" || eid === "power" || eid === "music")
    // room inside a capsule, in the bar's direction: Caelestia's capsules are roomy (12 px); the workspace dots are small and
    // already have their own spacing, so they get a little less
    readonly property real capP: ((bar.caps && !noCapsule) ? (bar.vert ? bar.rm.capPad : bar.rm.capPadH) : (bar.rail ? (bar.splitRail ? 2 : 4) : 0))
                                 - ((bar.caps && !noCapsule && eid === "workspaces") ? 3 : 0)
    readonly property var it: ld.item
    // the element's length in the bar's direction (a left / right bar measures down, the others across)
    readonly property real along: (ld.status === Loader.Ready && it !== null) ? (bar.vert ? it.implicitHeight : it.implicitWidth) : 0

    visible: along > 0
    width: bar.vert ? bar.bt : along + (pad + capP) * 2
    height: bar.vert ? along + (pad + capP) * 2 : bar.bt

    // the capsule (a rail with "Capsules" on): barH + 8 thick (40 px at the normal size), a 4 px gutter to the rail's edge
    Rectangle {
        visible: slot.bar.caps && !slot.noCapsule
        x: slot.bar.vert ? slot.bar.rm.gutter : 0
        y: slot.bar.vert ? 0 : slot.bar.rm.gutter
        width: slot.bar.vert ? slot.width - slot.bar.rm.gutter * 2 : slot.width
        height: slot.bar.vert ? slot.height : slot.height - slot.bar.rm.gutter * 2
        radius: Math.min(width, height) / 2
        color: Qt.alpha(slot.bar.ac, slot.bar.pal.light ? 0.09 : 0.10)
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
