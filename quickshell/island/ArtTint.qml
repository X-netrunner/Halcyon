import QtQuick

// The colour of a cover picture, for the shadow behind it: reads an 8x8 copy once per picture.
// tint stays transparent (the caller keeps its own colour) with no picture or a grey one.
Canvas {
    id: c
    property url art
    property color tint: "transparent"
    property string held: ""
    width: 8; height: 8
    opacity: 0
    function take() {
        if (held !== "" && held !== String(art)) unloadImage(held)
        held = String(art); tint = "transparent"
        if (held === "") return
        if (isImageLoaded(held)) requestPaint(); else loadImage(held)
    }
    onArtChanged: take()
    onAvailableChanged: if (available) take()
    onImageLoaded: requestPaint()
    onPaint: {
        if (held === "" || !isImageLoaded(held)) return
        var x = getContext("2d")
        x.clearRect(0, 0, 8, 8)
        x.drawImage(held, 0, 0, 8, 8)
        var d = x.getImageData(0, 0, 8, 8).data, r = 0, g = 0, b = 0, n = 0
        for (var i = 0; i < d.length; i += 4) {
            var w = Math.max(d[i], d[i + 1], d[i + 2]) - Math.min(d[i], d[i + 1], d[i + 2])     // colourful pixels count most
            r += d[i] * w; g += d[i + 1] * w; b += d[i + 2] * w; n += w
        }
        tint = n > 64 * 16 ? Qt.rgba(r / n / 255, g / n / 255, b / n / 255, 1) : "transparent"
    }
}
