import QtQuick
import QtQuick.Effects

// Clips what is inside with a curved top and / or bottom edge instead of a straight line (the notification list, the Settings pages).
// Same idea as FadeEdges.qml: the content is drawn into a layer and a mask is applied to it, so it works on any background.
//
//   RoundClip { Layout.fillWidth: true; Layout.fillHeight: true; bottomRadius: 14
//       ListView { anchors.fill: parent; ... }      // the default property is the content
//   }
//
// topRadius / bottomRadius: 0 = a straight edge on that side. Keep the content's own `clip: true`: this only rounds the corners.
Item {
    id: rc
    property real topRadius: 0
    property real bottomRadius: 14
    default property alias content: holder.data

    Item {
        id: holder
        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect { maskEnabled: true; maskSource: maskItem; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
    }
    RoundMask { id: maskItem; anchors.fill: parent; topRadius: rc.topRadius; bottomRadius: rc.bottomRadius }
}
