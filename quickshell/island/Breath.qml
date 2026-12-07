import QtQuick

// A slow, soft "breath": while `active` the target's opacity eases down to `low` and back up, over `period` ms. It restores the target to
// full opacity when it stops. Put it on a plain item that has no opacity binding of its own (the animation owns the opacity while it runs).
//   target  the item that breathes      active  breathe now?      low  how faint the out-breath gets      period  one full breath, in ms
SequentialAnimation {
    id: br
    property Item target: null
    property bool active: false
    property real low: 0.45
    property int period: 2800

    loops: Animation.Infinite
    running: active && target !== null
    NumberAnimation { target: br.target; property: "opacity"; from: 1; to: br.low; duration: br.period / 2; easing.type: Easing.InOutSine }
    NumberAnimation { target: br.target; property: "opacity"; from: br.low; to: 1; duration: br.period / 2; easing.type: Easing.InOutSine }
    onRunningChanged: if (!running && target) target.opacity = 1
}
