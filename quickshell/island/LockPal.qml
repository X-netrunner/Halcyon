import QtQuick
import "Tokens.js" as Tok

// The lock screen's own colours: Settings > Login builder > Look > Colours = Same as the desktop | Dark | Light | Auto (by the wallpaper).
// Everything the lock screen and the login layouts read from `pal` is here. Colours that depend on dark or light are made again for the
// chosen side from the same wallpaper hues the real Pal uses (the real Pal.light is NOT touched: the desktop behind keeps its theme);
// everything else is handed through. With "Same as the desktop" every value is the real one.
QtObject {
    id: lp
    property var base                         // the real Pal
    property string mode: "system"            // system | dark | light | auto
    property real lum: 0.1                    // how bright the lock screen's background is (0 .. 1), for auto
    property bool lastLight: false
    readonly property bool wantLight: {
        if (mode === "light") return true
        if (mode === "dark") return false
        if (mode === "auto") return lum > 0.55 ? true : (lum < 0.40 ? false : lastLight)
        return base ? base.light : false
    }
    onWantLightChanged: lastLight = wantLight
    readonly property bool flip: mode !== "system" && base && wantLight !== base.light
    readonly property bool light: wantLight

    function hueOf(c, fb) { var h = c.hslHue; return (h === undefined || h < 0 || isNaN(h)) ? fb : h }
    readonly property real h0: base ? hueOf(base.rawBg, hueOf(base.rawAccent, 0.62)) : 0.62
    readonly property real s0: base ? Math.min(0.32, base.rawBg.hslSaturation * 0.8 + 0.06) : 0.1

    readonly property color bg: !flip ? base.bg : (wantLight ? Qt.hsla(h0, s0, 0.955, 1) : base.rawBg)
    readonly property color surface: !flip ? base.surface : (wantLight ? Qt.hsla(h0, s0, 0.905, 1) : base.rawSurface)
    readonly property color surfaceHi: !flip ? base.surfaceHi : (wantLight ? Qt.hsla(h0, s0, 0.86, 1) : base.rawSurfaceHi)
    readonly property color accent: !flip ? base.accent : (wantLight
        ? base.readableOnLight(hueOf(base.rawAccent, h0), Math.max(0.30, Math.min(0.62, base.rawAccent.hslSaturation + 0.14)), 0.40) : base.rawAccent)
    readonly property color accent2: !flip ? base.accent2 : (wantLight
        ? base.readableOnLight(hueOf(base.rawAccent2, h0), Math.max(0.26, Math.min(0.58, base.rawAccent2.hslSaturation + 0.10)), 0.41) : base.rawAccent2)
    readonly property color text: !flip ? base.text : (wantLight ? Qt.hsla(h0, 0.20, 0.13, 1) : base.rawText)
    readonly property color muted: !flip ? base.muted : (wantLight ? Qt.hsla(h0, 0.10, 0.35, 1) : base.rawMuted)
    // the grey family: text and muted at fixed strengths. Use these, not a one-off Qt.alpha.
    readonly property color wash1: Qt.alpha(text, 0.05)
    readonly property color wash2: Qt.alpha(text, 0.08)
    readonly property color wash0: Qt.alpha(text, 0)
    readonly property color wash3: Qt.alpha(text, 0.16)
    readonly property color wash4: Qt.alpha(text, 0.24)
    readonly property color textFaint: Qt.alpha(text, 0.36)
    readonly property color textDim: Qt.alpha(text, 0.52)
    readonly property color textSoft: Qt.alpha(text, 0.74)
    readonly property color mutedFaint: Qt.alpha(muted, 0.5)
    readonly property color mutedSoft: Qt.alpha(muted, 0.72)
    readonly property color mutedHi: Qt.alpha(muted, 0.9)
    readonly property color good: wantLight ? "#2e8a4d" : "#8fcfa0"
    readonly property color warn: wantLight ? "#a8730f" : "#e5c07b"
    readonly property color bad: wantLight ? "#c43e3e" : "#e58a8a"
    readonly property color line: !flip ? base.line : Qt.alpha(text, 0.08)
    readonly property color lineTint: !flip ? base.lineTint : line
    readonly property color lineSoft: !flip ? base.lineSoft : Qt.alpha(text, 0.04)
    readonly property color lineFocus: Qt.alpha(accent, 0.55)
    readonly property color fill: Qt.alpha(text, wantLight ? 0.06 : 0.055)
    readonly property color fillHover: Qt.alpha(text, wantLight ? 0.10 : 0.095)
    readonly property color field: Qt.alpha(text, wantLight ? 0.07 : 0.05)
    readonly property color boxFill: !flip ? base.box(Qt.alpha(base.surface, 0.85)) : Qt.alpha(surface, 0.85)
    readonly property color ringFill: !flip ? base.box(Qt.alpha(base.surface, 0.9)) : Qt.alpha(surface, 0.9)
    function box(c) { return !flip ? base.box(c) : c }
    readonly property bool solid: !flip ? base.solid : false

    // handed through
    readonly property string uiFont: base.uiFont
    readonly property string serifFont: base.serifFont
    readonly property string mono: base.mono
    readonly property string font: base.font
    readonly property int tCap: base.tCap
    readonly property int tBody: base.tBody
    readonly property int tTitle: base.tTitle
    readonly property int tDisplay: base.tDisplay
    readonly property real motion: base.motion
    readonly property bool calm: base.calm
    readonly property bool zen: base.zen
    readonly property int dFast: base.dFast
    readonly property int dMed: base.dMed
    readonly property int dSlow: base.dSlow
    readonly property var curve: base.curve
    readonly property real decor: base.decor
    readonly property real starSlow: base.starSlow
    readonly property int artFps: base.artFps
    readonly property int artQuality: base.artQuality
    readonly property bool gpuLines: base.gpuLines
    readonly property real growth: base.growth
    readonly property bool growthOn: base.growthOn
    readonly property string skyShader: base.skyShader
    readonly property real rLg: base.rLg
    readonly property var swatches: base.swatches
    readonly property real bw: base.bw
}
