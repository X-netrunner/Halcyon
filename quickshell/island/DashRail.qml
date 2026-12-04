import QtQuick

// A thin vertical dashed line made of small rounded dashes (the rail the constellation look hangs its stars on).
// Give it a height and it fills it; every dash has round ends, so there is no hard edge anywhere on it.
Item {
    id: rail
    property color color: "white"
    property real dash: 3
    property real gap: 5
    width: 2

    Repeater {
        model: Math.max(0, Math.ceil(rail.height / (rail.dash + rail.gap)))
        delegate: Rectangle {
            required property int index
            x: 0
            y: index * (rail.dash + rail.gap)
            width: rail.width
            height: Math.max(0, Math.min(rail.dash, rail.height - y))
            radius: width / 2
            color: rail.color
        }
    }
}
