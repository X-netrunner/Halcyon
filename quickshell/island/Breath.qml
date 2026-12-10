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
    // Calm by construction: whatever a caller asks for, one full breath is never shorter than 4.2 s (callers' periods are stretched
    // by 1.7) and the dip is shallow (the faintest it gets is pulled 45 % of the way back toward full), so nothing ever flickers.
    readonly property int calmPeriod: Math.max(4200, Math.round(period * 1.7))
    readonly property real calmLow: 1 - (1 - low) * 0.55

    loops: Animation.Infinite
    running: active && target !== null
    NumberAnimation { target: br.target; property: "opacity"; from: 1; to: br.calmLow; duration: br.calmPeriod / 2; easing.type: Easing.InOutSine }
    NumberAnimation { target: br.target; property: "opacity"; from: br.calmLow; to: 1; duration: br.calmPeriod / 2; easing.type: Easing.InOutSine }
    onRunningChanged: if (!running && target) target.opacity = 1
}
