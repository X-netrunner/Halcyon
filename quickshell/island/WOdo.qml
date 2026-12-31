import QtQuick

// A widget's number that rolls to its new value: Odometer dressed like WLbl (b = the WBase body).
Odometer {
    property var b: null
    pal: b ? b.pal : null
    color: b ? b.fg : "#dcdde8"
    font.features: ({ "zero": 1 }); font.family: b ? b.face : "sans-serif"
    font.weight: font.pixelSize < 20 ? Font.Normal : Font.Light
    style: (b && !b.boxed && b.outlineColor.a > 0.04) ? Text.Raised : Text.Normal
    styleColor: b ? b.outlineColor : "transparent"
}
