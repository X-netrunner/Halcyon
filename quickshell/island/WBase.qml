import QtQuick
import "Greys.js" as Greys

// The common ground of every desktop widget body (WClock, WMetric, WMusic ...). WidgetHost.qml (the frame) creates the body and
// hands itself over as `w`; everything a body needs comes from there: the palette, the feeds (`env` = the shell), the look
// (colours, font, text size) and the options picked in the Widget builder. A body only has to set its implicitWidth / implicitHeight.
Item {
    id: base
    property var w: null                                   // the WidgetHost that holds this widget

    readonly property var pal: w ? w.pal : null
    readonly property var env: w ? w.env : null
    readonly property string style: w ? w.style : ""
    readonly property string kind: w ? w.type : ""
    readonly property color accent: w ? w.accent : "#9aa9d4"
    readonly property color fg: w ? w.fg : "#dcdde8"
    readonly property color dim: w ? w.dim : "#9496a8"
    readonly property color track: w ? w.track : Qt.alpha(Greys.white, 0.15)
    readonly property string face: w ? w.face : "sans-serif"
    readonly property string icons: w ? w.iconFont : "JetBrainsMono Nerd Font"
    readonly property real fs: w ? w.fs : 1
    readonly property real boost: w ? w.boost : 0                // Readability (look.contrast)
    readonly property color outlineColor: w ? w.outlineColor : "transparent"
    // the widget has a box of its own (glass, solid, pill): the text sits on that, so it never gets the thin outline round each letter
    // (the outline is for text straight on the wallpaper; on a box it only made every glyph edge soft and jagged)
    readonly property bool boxed: w ? w.bodyOp >= 0.5 : false
    readonly property bool live: w ? w.live : false        // on screen: readers and timers run only then
    readonly property bool editing: w ? w.editing : false
    // how big the widget is (sz() and fz() apply it, so the widget is laid out at its real size) and how many real pixels one widget pixel covers: anything that is
    // rasterised first (a Shape layer, a Canvas, an Image) is made at this size, so it is sharp at any size and not a small
    // picture stretched up
    readonly property real zoom: w ? w.k : 1
    readonly property real rs: Math.max(1, Screen.devicePixelRatio || 1)
    property bool hidden: false                            // the body asks the frame to hide the whole widget (nothing to show)

    function opt(k, d) {
        var v = (w && w.opts) ? w.opts[k] : undefined
        return v === undefined ? d : v
    }
    function sz(n) { return Math.round(n * fs * zoom) }    // a size in real pixels: the look's text size and the widget's own size both applied here, nothing is stretched afterwards
    function fz(n) { return Math.round((n < 13 ? Math.max(n, 12.5) : n) * fs * zoom) }     // a FONT size: the same, but nothing is drawn smaller than 12.5 px (labels of 10 and 11 px were unreadable straight on a wallpaper)
    function glyph(cp) { return String.fromCodePoint(cp) }
    function clamp01(v) { return Math.max(0, Math.min(1, v)) }
    // colour of a value that can be too high / too low: the lit colour, turning amber then red
    function level(v, hiWarn, hiBad) {
        if (!pal) return accent
        if (v >= hiBad) return pal.bad
        if (v >= hiWarn) return pal.warn
        return accent
    }
}
