import QtQuick

// One highlight that glides to the selected tab. Put it before the tabs' positioner, as its sibling;
// the selected tab sets `target` to itself. The first placement does not glide.
Rectangle {
    id: g
    property var pal
    property bool still: false
    property Item target: null
    property bool placed: false
    readonly property bool moves: placed && !still && !(pal && pal.motion !== undefined && pal.motion <= 0.05)
    readonly property int ms: pal && pal.dMed ? pal.dMed : 220
    // where the target sits in this item's parent (reading x / y on the way up keeps the binding live)
    function at(prop) { var v = 0; for (var i = target; i && i !== g.parent; i = i.parent) v += i[prop]; return v }
    x: target ? at("x") : 0
    y: target ? at("y") : 0
    width: target ? target.width : 0
    height: target ? target.height : 0
    visible: !!target && target.visible
    onTargetChanged: if (target && !placed) Qt.callLater(function () { g.placed = true })
    Behavior on x { enabled: g.moves; NumberAnimation { duration: g.ms; easing.type: Easing.OutCubic } }
    Behavior on y { enabled: g.moves; NumberAnimation { duration: g.ms; easing.type: Easing.OutCubic } }
    Behavior on width { enabled: g.moves; NumberAnimation { duration: g.ms; easing.type: Easing.OutCubic } }
}
