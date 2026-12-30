import QtQuick

// A slider dragged past an end stretches a little that way and springs back on release.
// `over` is pixels past an end: positive beyond the maximum, negative below the minimum.
Scale {
    id: s
    property var pal
    property real over: 0
    property real length: 1
    property real breadth: 0
    property bool vertical: false
    readonly property bool still: !!pal && pal.motion !== undefined && pal.motion <= 0.05
    property real shown: still ? 0 : Math.sign(over) * 8 * (1 - Math.exp(-Math.abs(over) / 60))
    Behavior on shown { enabled: s.over === 0; NumberAnimation { duration: s.pal && s.pal.dMed ? s.pal.dMed : 220; easing.type: Easing.OutBack } }
    readonly property real grow: 1 + Math.abs(shown) / Math.max(1, length)
    origin.x: vertical ? breadth / 2 : (shown >= 0 ? 0 : length)
    origin.y: vertical ? (shown >= 0 ? length : 0) : breadth / 2
    xScale: vertical ? 1 : grow
    yScale: vertical ? grow : 1
}
