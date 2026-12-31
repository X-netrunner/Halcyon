import QtQuick

Gradient {
    id: wash
    required property color accent
    property color base: "transparent"
    GradientStop { position: 0.4; color: wash.base.a > 0 ? wash.base : Qt.alpha(wash.accent, 0) }
    GradientStop { position: 1; color: wash.base.a > 0 ? Qt.tint(wash.base, Qt.alpha(wash.accent, 0.05)) : Qt.alpha(wash.accent, 0.05) }
}
