// The outline of a sheet hanging from the bar, drawn like a rubber band with a weight on it (StatusPop.qml).
// x, y: the sheet's left edge and the bar's underside. w, h: width and current height. t: progress 0..1 (above 1 = the spring's overshoot).
// r: the radius of the bar's end. flushL / flushR: that side runs straight on from the end of the bar.
function path(x, y, w, h, t, r, flushL, flushR) {
    if (h < 0.5 || w < 1) return ""
    var s = Math.sin(Math.PI * Math.max(0, Math.min(1, t)))           // strongest half way, gone at rest
    var pinch = s * Math.min(26, w * 0.05)                            // the sides draw in
    var sag = s * 30 + Math.max(0, t - 1) * 90                        // the weight pulls the middle of the bottom down
    var f = Math.min(r, h / 2), c = Math.min(r, h - f)
    var fl = flushL ? 0 : f, fr = flushR ? 0 : f
    var pl = flushL ? pinch * 0.35 : pinch, pr = flushR ? pinch * 0.35 : pinch
    var R = x + w, B = y + h
    function n(v) { return Math.round(v * 10) / 10 }
    function p() { return Array.prototype.map.call(arguments, n).join(" ") }
    return "M " + p(x - fl, y) + " L " + p(R + fr, y)
        + " Q " + p(R, y, R, y + f)
        + " C " + p(R - pr, y + h * 0.4, R - pr, y + h * 0.65, R, B - c)
        + " Q " + p(R, B, R - c, B)
        + " C " + p(R - w * 0.3, B + sag, x + w * 0.3, B + sag, x + c, B)
        + " Q " + p(x, B, x, B - c)
        + " C " + p(x + pl, y + h * 0.65, x + pl, y + h * 0.4, x, y + f)
        + " Q " + p(x, y, x - fl, y) + " Z"
}
