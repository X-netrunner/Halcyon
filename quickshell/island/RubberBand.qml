import QtQuick

// Put inside any Flickable / ListView / GridView: dragging past an end rubber-bands (Qt's own overshoot),
// and the wheel or touchpad gives the same pull and springs back. Off with reduced motion. Idle: nothing runs.
WheelHandler {
    id: band
    property var pal
    property Flickable view: null
    readonly property bool still: !!pal && pal.motion !== undefined && pal.motion <= 0.05
    property real pull: 0
    property Translate shift: Translate {}
    target: null
    blocking: false
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

    function apply() { if (view) view.boundsBehavior = still ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds }
    onStillChanged: apply()
    // declared inside a Flickable it lands on the content item: move up to the view itself
    Component.onCompleted: {
        view = (parent as Flickable) || (parent ? parent.parent as Flickable : null)
        if (!view) return
        parent = view
        apply()
        view.contentItem.transform = [shift]
    }

    onWheel: event => {
        if (still || !view) return
        var side = view.contentHeight <= view.height && view.contentWidth > view.width
        if (!side && view.contentHeight <= view.height) return
        var d = side ? (event.angleDelta.x || event.angleDelta.y) : event.angleDelta.y
        var past = d > 0 ? (side ? view.atXBeginning : view.atYBeginning) : d < 0 ? (side ? view.atXEnd : view.atYEnd) : false
        if (!past) return
        back.stop()
        pull = Math.max(-24, Math.min(24, pull + d * 0.1 * (1 - Math.abs(pull) / 30)))
        rest.restart()
    }
    onPullChanged: {
        if (!view) return
        var side = view.contentHeight <= view.height && view.contentWidth > view.width
        shift.x = side ? pull : 0
        shift.y = side ? 0 : pull
    }
    property Timer rest: Timer { interval: 90; onTriggered: band.back.restart() }
    property NumberAnimation back: NumberAnimation { target: band; property: "pull"; to: 0; duration: band.pal && band.pal.dMed ? band.pal.dMed : 220; easing.type: Easing.OutCubic }
}
