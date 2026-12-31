import QtQuick
import Quickshell.Services.Mpris
import "WidgetData.js" as WD
import "Greys.js" as Greys

// One desktop widget: the frame (the surface, the colours, the position) around a body (WClock, WMetric, WMusic ...).
//   Normal: it sits where the Desktop builder put it and the body works (buttons, scroll).
//   editing: a drag handle over it. Drag = move (snaps to the screen's middle and edges AND to the other widgets: lined up with
//            them, or one gap (snapGap px) beside / under them; hold Alt or Ctrl to move freely), the corner dot = resize (the top-left
//            corner stays put), the wheel = resize, arrow keys = nudge (DesktopEditor), a click picks it, a double click opens it in the
//            Widget builder.
// The look comes from item.look (WidgetData.js), the options from item.opts; the host turns them into the colours / fonts the body uses.
Item {
    id: host
    property var pal
    property var env                         // the shell: stats, net, player, focusState ... and the actions a widget can run
    property var item: null                   // { uid, type, px, py, scale, style, opts, look }
    property bool editing: false
    property bool selected: false            // the one picked widget (it gets the name, the buttons and the corner dot)
    property bool grouped: false             // one of SEVERAL picked widgets (Ctrl / Shift): outlined, dragged together
    property bool inSel: false               // picked at all (alone or in a group)
    property var movers: null                // function() -> the hosts that move together with a drag of this one (DeskWidgets.moversOf)
    property real viewScale: 1               // how small the whole screen is drawn (the lock screen builder's picture): handles keep their size
    property bool menus: false               // a right click asks for a menu (menuRequested); no row of buttons beside the picked widget
    property bool preview: false              // the Widget builder's big picture: no placement, sits at 0, 0
    property bool inert: false                // the lock screen: a click shield sits over the body, so nothing in it can be clicked or scrolled (a type in WD.lockButtons keeps its buttons)
    property real lockLum: -1                 // >= 0: this widget is on the lock screen, whose background is this bright (linear 0 .. 1): the blurred wallpaper under its tint sheet, or the plain theme colour
    property bool shown: true                 // the desktop can be seen (not covered by a full-screen app)
    property real screenW: 1920
    property real screenH: 1080
    property real margin: 24
    property real topInset: 24
    property real bottomInset: 24
    property real snapGap: 16                 // the space snapping leaves between two widgets
    property real gridSnap: 0                 // > 0: moving snaps to this grid (px), set by the desktop editor
    property var collect: null                // function(uid) -> [{ x, y, w, h }]: where the other widgets are (DeskWidgets)
    property var others: []
    property real pinX: 0
    property real pinY: 0
    // links (item.link, see WidgetData.js): DeskWidgets hands over the host this widget follows and the outer width the whole chain shares
    property var linkHost: null
    property real forceW: 0
    property real extL: 0                     // room the widgets linked on this chain's LEFT need (DeskWidgets.chainExt): the chain root never sits closer to the edge
    property real extR: 0                     // ... and on its right
    function chainX(v) { return Math.max(margin + extL, Math.min(v, screenW - margin - vw - extR)) }
    // The saved position (px) belongs to the WHOLE chain (followers on the left / right included), not to this widget alone:
    // the chain's left edge sits at  margin + px * (free room left over by the chain).  So when a follower gets wider (uptime
    // "9m" -> "2h 59m") the chain grows from its own edge and pushes this widget along, and when it gets narrower again
    // (uptime back to "0m") everything returns to exactly where you left it. Before, px was relative to this widget only, so
    // every width change of a follower slid the whole chain and it never came back.
    readonly property real chainW: extL + vw + extR
    property var chainRoot: null              // the first widget of the chain this one belongs to (itself when it is not linked): dragging ANY widget of the chain drags that one, and the rest follow

    signal picked(string uid, int mods)           // mods = the keyboard modifiers of the press (Ctrl / Shift add to the selection); -1 = a plain click on one of several picked widgets, no drag
    signal droppedMany(var list)                  // several widgets were dragged together: [{ uid, px, py }]
    signal dragMoved(real guideX, real guideY)    // -1 = no guide line on that axis
    signal dropped(string uid, real px, real py)
    signal rescaled(string uid, real s)
    signal toggleOffRequested(string uid)
    signal removeRequested(string uid)
    signal openRequested(string uid)
    signal styleRequested(string uid, string style)     // a style picked right on the desktop (the strip under the name chip)
    signal menuRequested(string uid, real x, real y)     // x, y in screen coordinates

    readonly property string type: item ? item.type : ""
    readonly property string uid: item ? item.uid : ""
    readonly property string style: item ? WD.styleOf(item) : ""
    // Linked widgets (Widget builder > Place > Link, "Same colours as its group", on by default): the colours come from the first
    // widget of the group (leadLook, null for that one itself) and the wallpaper is read behind the whole group (groupHosts), so the
    // members make the same colour choice instead of splitting into dark text here and light text there.
    property var leadLook: null
    property var groupHosts: []
    readonly property var ownLook: WD.look(item ? item.look : null)
    readonly property bool groupCol: ownLook.groupColours && groupHosts.length > 1
    readonly property var look: groupCol && leadLook ? WD.withColours(ownLook, WD.look(leadLook)) : ownLook
    // the rectangle the whole group covers (screen pixels); the hosts' x / y / vw / vh are read here, so it follows a drag
    readonly property var groupRect: {
        if (!groupCol) return null
        var x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9
        for (var i = 0; i < groupHosts.length; i++) {
            var h = groupHosts[i]
            if (!h) continue
            x0 = Math.min(x0, h.x); y0 = Math.min(y0, h.y); x1 = Math.max(x1, h.x + h.vw); y1 = Math.max(y1, h.y + h.vh)
        }
        return x1 > x0 ? { x: x0, y: y0, w: x1 - x0, h: y1 - y0 } : null
    }
    readonly property var opts: {
        var t = WD.typeOf(type), o = {}
        if (t) for (var i = 0; i < t.opts.length; i++) o[t.opts[i].k] = t.opts[i].def
        if (item && item.opts) for (var k in item.opts) o[k] = item.opts[k]
        return o
    }

    // ---- what the body uses
    // look.contrast (0 .. 1, "Readability" in the Widget builder) lifts the lit colour toward white, brightens the quiet text,
    // and draws a soft outline round every letter, so it reads on a busy wallpaper (no box is ever drawn for "No box").
    // look.depth ("Colour depth") pours the accent into the box, the quiet text, the bars and the hairline.
    // Settings > Widget builder: one halo switch and one readability offset for every widget (the shell's opt)
    readonly property var gOpt: (env && env.opt) ? env.opt : ({})
    readonly property real boost: Math.max(0, Math.min(1, look.contrast + Number(gOpt.widgetReadability || 0) / 100))
    // look.match ("Match wallpaper accent"): the lit colour, the text and the box all follow the wallpaper accent, whatever the colour pickers say
    readonly property bool match: look.match === true
    readonly property string toneEff: match ? "theme" : look.tone
    readonly property string textToneEff: match ? "theme" : look.textTone
    readonly property real depth: match ? Math.max(look.depth, 0.6) : look.depth
    // ---- bright wallpaper: when the picture right behind this widget is bright (and the widget has no dark box of its own),
    // the theme text would be pale on pale. Then the text, the lit colour and the bars turn DARK but keep the wallpaper's accent hue,
    // with a light halo, so they read on any wallpaper. Only for the "Theme" text colour: a colour you picked yourself stays as you set it.
    readonly property real bodyOp: (look.surface === "clear" || look.surface === "outline") ? 0 : look.op
    // the patch of wallpaper behind this widget (screen fractions); the preview in the builder looks at the whole picture
    readonly property real fX: preview ? 0 : (groupRect ? groupRect.x : x) / Math.max(1, screenW)
    readonly property real fY: preview ? 0 : (groupRect ? groupRect.y : y) / Math.max(1, screenH)
    readonly property real fW: preview ? 1 : (groupRect ? groupRect.w : vw) / Math.max(1, screenW)
    readonly property real fH: preview ? 1 : (groupRect ? groupRect.h : vh) / Math.max(1, screenH)
    // on the lock screen the wallpaper is blurred (an even patch) and under a tint sheet, so the patch behind a widget is one even brightness (lockLum), not the desktop picture
    readonly property bool onLockBg: lockLum >= 0
    readonly property real wallLum: onLockBg ? lockLum : (pal ? pal.lumAt(fX, fY, fW, fH) : 0.1)
    readonly property real wallSpread: onLockBg ? 0 : (pal ? pal.lumSpreadAt(fX, fY, fW, fH) : 0)
    readonly property real wallMax: onLockBg ? lockLum : (pal ? pal.lumMaxAt(fX, fY, fW, fH) : 0.1)
    // ---- Dim behind widgets (Settings > Widget builder; opt.widgetDim): a dark shade between the wallpaper and the words.
    //   wall     the whole wallpaper is dimmed (Wallpaper.qml draws it; the default: even, nothing patchy)
    //   auto     a feathered shade behind this widget only when the patch is bright or busy (light wallpapers, mixed corners)
    //   widgets  that shade behind every widget
    //   off      nothing
    // The colour choice below sees the wallpaper as it is AFTER the shade, so the text goes back to the plain light look.
    readonly property string dimMode: gOpt.widgetDim || "wall"
    readonly property real dimAmt: Math.max(0.1, Math.min(0.8, gOpt.widgetDimAmt !== undefined ? Number(gOpt.widgetDimAmt) : 0.35))
    readonly property bool shadeHere: !onLockBg && !preview && bodyOp < 0.5
                                      && (dimMode === "widgets" || (dimMode === "auto" && (wallMax > 0.15 || wallSpread > 0.12)))
    readonly property real scrim: onLockBg ? 0 : (dimMode === "wall" ? dimAmt : (shadeHere ? dimAmt : 0))      // (the builder's preview is dimmed like the desktop)
    // The time-of-day grade (Settings > Splash, sky & time of day) lays a colour wash and a dim over the picture too: at night a pale sky
    // is mid grey on screen. The picture is judged as it is SEEN, after that wash and after the dim above (a near-white sky in the file
    // used to give the clock dark text on what looked grey at night, while every other widget stayed light).
    readonly property var tod: (!onLockBg && !preview && env && env.todGrade) ? env.todGrade : null
    readonly property real todLum: tod ? relLum(Qt.rgba(tod.r, tod.g, tod.b, 1)) : 0
    function seen(l) { return tod ? (l * (1 - tod.tint) + tod.tint * todLum) * (1 - tod.dim) : l }
    readonly property real seenK: tod ? (1 - tod.tint) * (1 - tod.dim) : 1          // how much of the picture's own contrast is left
    readonly property real backLum: seen(wallLum) * (1 - scrim)
    readonly property real backSpread: wallSpread * seenK * (1 - scrim)
    readonly property real backMax: seen(wallMax) * (1 - scrim)
    readonly property real effLum: backLum * (1 - bodyOp) + 0.012 * bodyOp     // linear luminance seen through the box (a dark glass box is ~0.012)
    readonly property bool themed: textToneEff === "theme"
    // 1) a BRIGHT patch: dark, accent-tinted text.   0.18 is where black text starts to beat white on contrast.
    //    Bright on average and with no truly dark part (a sky with a gradient counts; it used to need a perfectly even patch,
    //    so light wallpapers almost always fell through to the outlined "mixed" look)
    readonly property bool autoTone: textToneEff === "auto"
    readonly property real effMin: (backMax - backSpread) * (1 - bodyOp) + 0.012 * bodyOp
    // with the wallpaper dimmed for the widgets (scrim) the patch must still be clearly bright AFTER the dim to get dark text: a pale
    // part of a dimmed busy picture otherwise turned the text dark on what now looks mid-dark (the light look with an outline reads there)
    // (0.32 still let a pale grey sky turn the clock alone dark while every other widget was light: with a dim on, dark text is kept for a
    // patch that is near white even after the dim)
    readonly property bool onBright: (themed || autoTone) && effLum > (scrim > 0 ? 0.5 : 0.22) && effMin >= (scrim > 0 ? 0.35 : 0.12)
    // 2) a MIXED patch (pink next to black ...): neither colour reads on all of it, so light text with a strong dark outline, like subtitles
    readonly property bool onMixed: themed && !onBright && bodyOp < 0.5 && backMax > 0.2 && (backSpread >= 0.15 || effLum > 0.2)
    readonly property color accentRaw: toneEff === "custom" ? look.color : (toneEff === "second" ? pal.accent2 : pal.accent)
    readonly property color accentInk: Qt.hsla(Math.max(0, accentRaw.hslHue), Math.min(1, Math.max(0.55, accentRaw.hslSaturation)), 0.22, 1)   // the accent, darkened to read on light
    readonly property color accentSoft: autoPair[0]      // light, coloured, and different from what is behind it: bars / dots on a busy patch
    readonly property color accentPick: onBright && toneEff !== "custom" ? accentInk
                                    : ((onMixed || autoTone) && toneEff !== "custom" ? accentSoft
                                       : (boost > 0 ? Qt.tint(accentRaw, Qt.rgba(1, 1, 1, 0.2 * boost)) : accentRaw))
    // the accent as readable LIGHT text that keeps its hue (the old "washed towards white" turned every colour into white on a busy wallpaper)
    readonly property color accentRawB: pal.accent2
    // (the same colour the terminal prompt gets: the accent's own hue and saturation, lifted to at least 62 % lightness so it reads)
    readonly property color vividA: Qt.hsla(Math.max(0, accentRaw.hslHue), Math.min(1, Math.max(0.65, accentRaw.hslSaturation)), Math.max(0.62, accentRaw.hslLightness), 1)
    readonly property color vividB: Qt.hsla(Math.max(0, accentRawB.hslHue), Math.min(1, Math.max(0.65, accentRawB.hslSaturation)), Math.max(0.62, accentRawB.hslLightness), 1)
    // ---- "Auto" text colour: of the wallpaper's own colours (accent, second colour, every swatch) plus white, take the one that stands out
    // best from what is right behind THIS widget: enough contrast against the brightest part of the patch, and a hue far from the
    // patch's own (pink text on a cyan corner, cyan on a pink one). [0] = the main colour, [1] = a second one for the quiet text.
    readonly property var backRgb: (pal && !onLockBg) ? pal.colorAt(fX, fY, fW, fH) : null
    function relLum(c) {
        function l(x) { return x <= 0.04045 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4) }
        return 0.2126 * l(c.r) + 0.7152 * l(c.g) + 0.0722 * l(c.b)
    }
    readonly property var autoPair: {
        var cands = [vividA, vividB]
        var sw = (pal && pal.swatches) ? pal.swatches : []
        for (var i = 0; i < sw.length && i < 6; i++) {
            var q = Qt.color(sw[i])
            cands.push(Qt.hsla(Math.max(0, q.hslHue), Math.min(1, Math.max(0.65, q.hslSaturation)), Math.max(0.62, q.hslLightness), 1))
        }
        cands.push(Qt.color(Greys.white))
        var rgb = backRgb, bHue = -1, bSat = 0
        if (rgb) { var bc = Qt.rgba(rgb[0], rgb[1], rgb[2], 1); bHue = bc.hslHue; bSat = bc.hslSaturation }
        var sc = []
        for (var j = 0; j < cands.length; j++) {
            var c = cands[j]
            var contrast = (relLum(c) + 0.05) / (backMax + 0.05)
            var sep = 0
            if (bHue >= 0 && c.hslHue >= 0) { var d = Math.abs(c.hslHue - bHue); if (d > 0.5) d = 1 - d; sep = Math.min(1, d * 2.2) * Math.min(1, bSat * 1.8) }
            sc.push({ c: c, h: c.hslHue, s: Math.min(contrast, 6) / 6 + 0.9 * sep + (j < 2 ? 0.1 : 0) - (contrast < 2.2 ? 1 : 0) })
        }
        sc.sort(function (a, b) { return b.s - a.s })
        var first = sc[0], second = sc.length > 1 ? sc[1] : sc[0]
        for (var m = 1; m < sc.length; m++) {
            var dh = Math.abs(sc[m].h - first.h); if (dh > 0.5) dh = 1 - dh
            if (dh >= 0.07) { second = sc[m]; break }
        }
        return [first.c, second.c]
    }
    readonly property color boxTint: Qt.alpha(accentRaw, 0.7 * depth)       // laid over the surface colour
    readonly property color fgPick: textToneEff === "custom" ? look.textColor
                                : (textToneEff === "light" ? Greys.white : (textToneEff === "dark" ? "#14151c"
                                   : (textToneEff === "accent" || textToneEff === "split" ? vividA : (textToneEff === "second" ? vividB
                                   : (onBright ? Qt.hsla(Math.max(0, accentRaw.hslHue), Math.min(0.7, accentRaw.hslSaturation), 0.10, 1)
                                      : ((onMixed || autoTone) ? autoPair[0]
                                                 : Qt.tint(pal.text, Qt.alpha(accentRaw, match ? 0.55 : 0.4 * depth))))))))
    readonly property color dimPick: (textToneEff === "split") ? Qt.alpha(vividB, 0.9)
                                 : ((textToneEff === "custom" || textToneEff === "light" || textToneEff === "dark" || textToneEff === "accent" || textToneEff === "second")
                                 ? Qt.alpha(fg, 0.62 + 0.26 * boost)
                                 : (onBright ? Qt.alpha(accentInk, 0.82 + 0.16 * boost)
                                    : ((onMixed || autoTone) ? Qt.alpha(autoPair[0], 0.8)
                                               : Qt.tint(Qt.tint(pal.muted, Qt.alpha(accentRaw, 0.5 * depth)), Qt.rgba(1, 1, 1, 0.3 * boost)))))
    // ---- Legibility safety net. Whatever the colour rules above chose (the accent, a custom colour, a split ...), if it would be hard to read on
    // what is behind THIS widget (periwinkle text on a pink wallpaper), it is replaced by white or near-black, whichever stands out more.
    // 3:1 is the WCAG bar for large text; the thin lines of a bar need 2:1.
    readonly property real contrastBack: 0.5 * effLum + 0.5 * (backMax * (1 - bodyOp) + 0.012 * bodyOp)
    function ratio(c, l) { var a = relLum(c); return (Math.max(a, l) + 0.05) / (Math.min(a, l) + 0.05) }
    readonly property color readable: ratio(Greys.white, contrastBack) >= ratio("#14151c", contrastBack) ? Qt.color(Greys.white) : Qt.color("#14151c")
    readonly property bool fgWeak: ratio(fgPick, contrastBack) < 3
    readonly property color fg: fgWeak ? readable : fgPick
    readonly property color dim: fgWeak ? Qt.alpha(readable, 0.74) : dimPick
    readonly property color accent: ratio(accentPick, contrastBack) < 2 ? readable : accentPick
    readonly property color outlineColor: fgWeak ? (readable.hslLightness > 0.5 ? Qt.rgba(0, 0, 0, 0.85) : Qt.rgba(1, 1, 1, 0)) : outlinePick
    readonly property color outlinePick: (onMixed || (autoTone && !onBright)) ? Qt.rgba(0, 0, 0, 0.9)
                                          : ((textToneEff === "dark" || onBright) ? Qt.rgba(1, 1, 1, 0) : Qt.rgba(0, 0, 0, 0.55 * boost))      // dark text on a light wallpaper has NO pale copy behind it: that copy, one pixel off, is what smeared it into a blurry double edge
    readonly property color track: onMixed ? Qt.alpha(accentSoft, 0.4) : Qt.alpha(onBright ? accentInk : accentRaw, 0.14 + 0.2 * depth)
    readonly property string face: look.font === "mono" ? pal.mono : (look.font === "serif" ? pal.serifFont : pal.uiFont)
    readonly property string iconFont: pal.font
    readonly property real fs: look.fs
    readonly property bool live: visible && shown && !off

    // ---- size and place
    readonly property real pad: (look.pad >= 0 ? look.pad : (look.surface === "clear" ? 4 : 14)) * k
    // a linked widget takes its leader's size; the rest of the chain follows because the leader's k does
    readonly property bool linked: linkHost !== null && !preview
    readonly property string linkSide: item ? WD.sideOf(item.linkSide) : "below"
    readonly property real linkGap: item && item.linkGap !== undefined ? Number(item.linkGap) : 14
    readonly property real k: resizing ? liveScale : (linked ? linkHost.k : (item ? item.scale : 1))
    readonly property bool off: item ? item.off === true : false          // switched off by you (the eye button / Widget builder): not drawn, nothing runs
    readonly property bool bodyHidden: off || (ld.item ? ld.item.hidden === true : false)
    property bool dragging: false
    property bool resizing: false
    property real dragX: 0
    property real dragY: 0
    property real liveScale: 1

    // natW = how wide it is on its own; linked widgets are all as wide as the widest of the chain (forceW)
    readonly property real natW: Math.max(24 * k, ld.implicitWidth + pad * 2)
    // (whole pixels, like x / y: a fractional edge puts the hairline and every corner between two pixels)
    width: Math.round(Math.max(natW, forceW))
    height: Math.round(Math.max(24 * k, ld.implicitHeight + pad * 2))
    transformOrigin: Item.TopLeft
    readonly property real vw: width          // the widget is laid out at its real size (WBase.sz), so there is no scale to apply
    readonly property real vh: height
    // while the corner dot resizes, the top-left corner is pinned (the saved position is a fraction of the free room, which shrinks as the widget grows)
    // a linked widget sits linkGap px from its leader: straight above / below it (same left edge, same width), or beside it
    // (left / right, centred on it; its leader's width counts, so when the leader grows this one is pushed along, never overlapped)
    // (the corner is rounded to a whole pixel: a fractional corner puts every letter and hairline between two pixels, which reads as soft, uneven text)
    x: Math.round(xRaw)
    y: Math.round(yRaw)
    readonly property real xRaw: preview ? 0 : (linked ? (linkSide === "right" ? linkHost.x + linkHost.vw + linkGap
                                : (linkSide === "left" ? linkHost.x - vw - linkGap : linkHost.x))
                             : (dragging ? dragX : (resizing ? pinX + extL : chainX(WD.posX(item || { px: 0 }, screenW, chainW, margin) + extL))))
    readonly property real yRaw: preview ? 0 : (linked ? (linkSide === "above" ? linkHost.y - vh - linkGap
                                : (linkSide === "below" ? linkHost.y + linkHost.vh + linkGap
                                   : linkHost.y + (linkHost.vh - vh) / 2))
                             : (dragging ? dragY : (resizing ? pinY : WD.posY(item || { py: 0 }, screenH, vh, topInset, bottomInset))))

    // where this widget lands when moved by dx, dy pixels (arrow keys): { uid, px, py }
    function nudgeCalc(dx, dy) {
        var lo = margin + extL, hi = Math.max(lo, screenW - vw - margin - extR)
        var tlo = topInset, thi = Math.max(tlo, screenH - vh - bottomInset)
        var nx = Math.max(lo, Math.min(hi, x + dx)), ny = Math.max(tlo, Math.min(thi, y + dy))
        return { uid: uid, px: WD.fracX(nx - extL, screenW, chainW, margin), py: WD.fracY(ny, screenH, vh, topInset, bottomInset) }
    }
    function nudge(dx, dy) {
        var c = nudgeCalc(dx, dy)
        dropped(c.uid, c.px, c.py)
    }
    visible: item !== null && (!bodyHidden || editing || preview)
    opacity: (bodyHidden && editing) ? 0.4 : 1

    // held in the editor: raised a little, over an accent shadow
    transform: Translate { y: host.dragging ? -3 / Math.max(0.2, host.viewScale) : 0 }
    DragLift { pal: host.pal; up: host.editing && host.dragging; radius: host.corner; unit: 1 / Math.max(0.2, host.viewScale) }

    // ---- the surface
    // ---- style families (WidgetData.js families): the colour of a solid box, of the hairline, and of a dark glass box
    readonly property color fillBase: look.fill === "ink" ? "#0c0d12" : (look.fill === "paper" ? "#f3eee3" : pal.surface)
    readonly property color edgeCol: look.edge === "soft" ? Qt.rgba(1, 1, 1, 0.14)
                                     : (look.edge === "ink" ? Qt.rgba(0.35, 0.27, 0.2, 0.35) : Qt.alpha(accent, 0.28 + 0.4 * depth))
    readonly property real inkMix: 0.35 * depth
    readonly property color glassTint: look.fill === "ink"
                                       ? Qt.rgba(0.04 + (accentRaw.r - 0.04) * inkMix, 0.04 + (accentRaw.g - 0.04) * inkMix, 0.07 + (accentRaw.b - 0.07) * inkMix, 0.9)
                                       : boxTint
    readonly property real corner: look.surface === "pill" ? height / 2 : (look.radius >= 0 ? Math.min(look.radius, height / 2) : pal.rLg)
    // the shade of "Dim behind widgets": feathered over ~40 px so it reads as the wallpaper getting darker there, not as a box.
    // Layer alpha a with 1 - (1 - a)^n = dimAmt, so the middle is exactly as dark as asked.
    Item {
        id: shade
        visible: host.shadeHere
        anchors.fill: parent
        readonly property int n: 10
        readonly property real a: 1 - Math.pow(1 - host.dimAmt, 1 / n)
        Repeater {
            model: shade.n
            delegate: Rectangle {
                required property int index
                anchors.fill: parent
                anchors.margins: -(index * 4 + 4)
                radius: host.corner - anchors.margins
                color: Qt.rgba(0, 0, 0, shade.a)
            }
        }
    }

    ArtTint { id: coverTint; z: -2; art: host.type === "music" && host.look.shadow && host.look.surface !== "clear" && Mpris.players.values.length > 0 ? (Mpris.players.values.find(p => p.isPlaying) || Mpris.players.values[0]).trackArtUrl : "" }
    Glass {
        id: widgetGlass
        shadowTint: coverTint.tint.a > 0 ? coverTint.tint : host.pal.accent
        visible: host.look.surface === "glass" || host.look.surface === "pill"
        anchors.fill: parent
        pal: host.pal
        jellyOn: false          // a desktop widget is sized and moved in the builder, it is not a box that opens
        radius: host.corner
        tint: host.glassTint
        opacityBody: host.look.op
        shadow: host.look.shadow
        shadowScale: 0.42                // a desktop widget rests on the wallpaper: a quiet, close shadow, not a dark ring round the box
        shadowReach: 0.62
        border.width: host.look.border ? 1 : 0
        border.color: host.edgeCol
    }
    Item {
        visible: host.look.surface === "solid"
        anchors.fill: parent
        Shadow { tint: widgetGlass.shadowTint; visible: host.look.shadow; z: -1; anchors.fill: parent; radius: host.corner; spread: 16; drop: 4; strength: 0.011 }
        Rectangle {
            anchors.fill: parent
            radius: host.corner
            color: Qt.alpha(Qt.tint(host.fillBase, host.boxTint), host.look.op)
            border.width: host.look.border ? 1 : 0
            border.color: host.edgeCol
        }
    }
    // Neon edge: a thin glow in the lit colour just outside the box (it takes the place of the shadow). A few feathered 1 px rings, like the halo below.
    Item {
        visible: host.look.glow && host.look.surface !== "clear"
        anchors.fill: parent
        Repeater {
            model: 6
            delegate: Rectangle {
                required property int index
                anchors.fill: parent
                anchors.margins: -(index + 1)
                radius: host.corner + index + 1
                color: "transparent"
                border.width: 1
                border.color: Qt.alpha(host.accent, 0.34 * Math.pow(1 - index / 6, 1.6))
            }
        }
    }
    // Bento tile: a 1 px light line just inside the top edge
    Rectangle {
        visible: host.look.shine && (host.look.surface === "solid" || host.look.surface === "glass")
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 1
        anchors.leftMargin: Math.min(host.corner * 0.6, host.width / 4)
        anchors.rightMargin: Math.min(host.corner * 0.6, host.width / 4)
        height: 1
        color: Qt.rgba(1, 1, 1, 0.14)
    }
    Rectangle {
        visible: host.look.surface === "outline"
        anchors.fill: parent
        radius: host.corner
        color: Qt.alpha(Qt.tint(host.pal.bg, host.boxTint), Math.min(1, host.look.op * 0.5 + 0.16 * host.depth))
        border.width: host.look.border ? 1.5 : 0
        border.color: Qt.alpha(host.accent, 0.85)
    }
    // "No box" (surface "clear") draws nothing at all: the words sit straight on the wallpaper. Readability only lifts the colours
    // a little and outlines the letters; it never puts a dark box behind them.

    // Soft halo: a faint, feathered dark glow behind the words, only where the wallpaper is BUSY behind them (high contrast spread).
    // On flat or even patches (a plain pink sky, a dark area) it fades out completely, so it is never seen as a blob.
    Item {
        id: halo
        readonly property real busy: Math.max(0, Math.min(1, (host.backSpread - 0.22) / 0.3))     // 0 = even patch, 1 = very busy
        // also where the patch is BRIGHT for pale text (a smooth pink sky has no spread, so "busy" never fired there and the words sat on it bare)
        readonly property real bright: host.onBright ? 0 : Math.max(0, Math.min(1, (host.backMax - 0.12) / 0.3))
        readonly property real strength: Math.max(busy, bright * 0.85) * (0.45 + 0.55 * host.boost)
        visible: host.look.halo !== false && host.gOpt.widgetHalo !== false && host.bodyOp < 0.5 && !host.preview && strength > 0.02
        anchors.fill: parent
        Repeater {
            model: 12
            delegate: Rectangle {
                required property int index
                anchors.fill: parent
                anchors.margins: -(index * 3 - 2)
                radius: Math.max(0, host.corner - anchors.margins)
                color: Qt.rgba(host.onBright ? 1 : 0, host.onBright ? 1 : 0, host.onBright ? 1 : 0, 0.026 * halo.strength)
            }
        }
    }

    // ---- the body
    Item {
        id: body
        anchors.fill: parent
        clip: host.look.surface !== "clear"
        Loader {
            id: ld
            x: host.pad; y: host.pad
            width: Math.max(0, host.width - host.pad * 2)     // the body is as wide as the frame: a linked widget stretches to the shared width
            asynchronous: false
            function load() {
                if (!host.item) return
                setSource(Qt.resolvedUrl(WD.fileOf(host.type)), { w: host })
            }
            Component.onCompleted: load()
            Connections { target: host; function onTypeChanged() { ld.load() } }
        }
    }
    // the click shield (lock screen): takes every press and scroll over the body, so no button, slider or wheel in it ever fires
    MouseArea {
        z: 40
        anchors.fill: parent
        enabled: host.inert && WD.lockButtons[host.type] !== true
        visible: enabled
        acceptedButtons: Qt.AllButtons
        onWheel: w => { w.accepted = true }
    }

    // ---- editing chrome
    Rectangle {
        visible: host.editing
        anchors.fill: parent
        anchors.margins: -2
        radius: host.corner + 2
        color: (host.selected || host.grouped) ? Qt.alpha(host.pal.accent, 0.08) : "transparent"
        border.width: ((host.selected || host.grouped) ? 2 : 1) / Math.max(0.2, host.viewScale)
        border.color: (host.selected || host.grouped) ? host.pal.accent : host.pal.textFaint
    }
    MouseArea {
        id: grab
        z: 50
        anchors.fill: parent
        visible: host.editing
        enabled: host.editing
        hoverEnabled: true
        acceptedButtons: host.menus ? (Qt.LeftButton | Qt.RightButton) : Qt.LeftButton
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        property real pressX: 0                 // (was sx / sy: the `var sx` inside onPositionChanged shadowed them, so the move was NaN and nothing dragged)
        property real pressY: 0
        property real ox: 0
        property real oy: 0
        property var tgt: null                  // the widget that really moves: this one, or (linked) the first of its chain
        property var mv: []                     // every widget that moves with the drag (several when a group is picked with Ctrl / Shift)
        property var mvx: []
        property var mvy: []
        property bool moved: false
        onPressed: m => {
            if (m.button === Qt.RightButton) {
                tgt = null; mv = []
                var q = grab.mapToItem(host.parent, m.x, m.y)
                host.menuRequested(host.uid, q.x, q.y)
                return
            }
            host.picked(host.uid, m.modifiers)         // the selection is updated right away (DesktopEditor)
            if (!host.inSel) { tgt = null; mv = []; return }      // Ctrl-click took it out of the group: nothing to drag
            var t = host.linked ? host.chainRoot : host
            if (!t) { tgt = null; mv = []; return }
            tgt = t; moved = false
            var p = grab.mapToItem(host.parent, m.x, m.y)
            pressX = p.x; pressY = p.y; ox = t.x; oy = t.y
            t.others = t.collect ? t.collect(t.uid) : []      // the widgets of the chain (and of the group) are not "others": they travel along
            var list = host.grouped && host.movers ? host.movers() : [t]
            if (list.indexOf(t) < 0) list = [t]
            mv = list; mvx = []; mvy = []
            for (var i = 0; i < list.length; i++) {
                mvx.push(list[i].x); mvy.push(list[i].y)
                list[i].dragX = list[i].x; list[i].dragY = list[i].y
                list[i].dragging = true
            }
        }
        onPositionChanged: m => {
            var t = tgt
            if (!pressed || !t || !t.dragging) return
            var p = grab.mapToItem(host.parent, m.x, m.y)
            if (Math.abs(p.x - pressX) + Math.abs(p.y - pressY) > 3) moved = true
            var nx = ox + p.x - pressX, ny = oy + p.y - pressY
            var gx = -1, gy = -1
            var lo = t.margin + t.extL, hi = t.screenW - t.vw - t.margin - t.extR
            var tlo = t.topInset, thi = t.screenH - t.vh - t.bottomInset
            // Alt held = move freely, no snapping (Ctrl and Shift pick several widgets)
            if ((m.modifiers & Qt.AltModifier) === 0) {
                var xo = [], yo = []
                for (var i = 0; i < t.others.length; i++) {
                    var o = t.others[i]
                    xo.push({ p: o.x, s: o.w, near: ny < o.y + o.h + 40 && ny + t.vh > o.y - 40 })   // beside it only if level with it
                    yo.push({ p: o.y, s: o.h, near: nx < o.x + o.w + 40 && nx + t.vw > o.x - 40 })   // under it only if above / below it
                }
                // the grid first (when it is on), then the other widgets / the middle / the edges win when they are close
                if (t.gridSnap > 0) {
                    nx = t.margin + Math.round((nx - t.margin) / t.gridSnap) * t.gridSnap
                    ny = t.topInset + Math.round((ny - t.topInset) / t.gridSnap) * t.gridSnap
                }
                var snapX = WD.snapAxis(nx, t.vw, lo, hi, t.screenW, xo, t.snapGap, 10)
                var snapY = WD.snapAxis(ny, t.vh, tlo, thi, t.screenH, yo, t.snapGap, 10)
                if (snapX) { nx = snapX.pos; gx = snapX.guide }
                if (snapY) { ny = snapY.pos; gy = snapY.guide }
            }
            t.dragX = Math.max(lo, Math.min(Math.max(lo, hi), nx))
            t.dragY = Math.max(tlo, Math.min(Math.max(tlo, thi), ny))
            if (mv.length > 1) {
                // a group keeps its shape: the same move for all of them, held back so none of them leaves the free area
                var dx = t.dragX - ox, dy = t.dragY - oy
                for (var k = 0; k < mv.length; k++) {
                    var h = mv[k]
                    var l2 = h.margin + h.extL, h2 = Math.max(l2, h.screenW - h.vw - h.margin - h.extR)
                    var t2 = h.topInset, b2 = Math.max(t2, h.screenH - h.vh - h.bottomInset)
                    dx = Math.max(l2 - mvx[k], Math.min(h2 - mvx[k], dx))
                    dy = Math.max(t2 - mvy[k], Math.min(b2 - mvy[k], dy))
                }
                for (var q = 0; q < mv.length; q++) { mv[q].dragX = mvx[q] + dx; mv[q].dragY = mvy[q] + dy }
            }
            t.dragMoved(gx, gy)
        }
        onReleased: m => {
            var t = tgt, list = mv
            tgt = null; mv = []
            if (!t || !t.dragging) return
            t.dragMoved(-1, -1)
            if (list.length > 1 && !moved) {
                // a plain click on one of several picked widgets (no drag): back to just that one
                for (var i = 0; i < list.length; i++) list[i].dragging = false
                if ((m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) === 0) host.picked(host.uid, -1)
                return
            }
            if (list.length > 1) {
                var out = []
                for (var j = 0; j < list.length; j++) {
                    var h = list[j]
                    h.dragging = false
                    out.push({ uid: h.uid, px: WD.fracX(h.dragX - h.extL, h.screenW, h.chainW, h.margin), py: WD.fracY(h.dragY, h.screenH, h.vh, h.topInset, h.bottomInset) })
                }
                host.droppedMany(out)
                return
            }
            t.dragging = false
            t.dropped(t.uid, WD.fracX(t.dragX - t.extL, t.screenW, t.chainW, t.margin), WD.fracY(t.dragY, t.screenH, t.vh, t.topInset, t.bottomInset))
        }
        onCanceled: {
            var t = tgt, list = mv
            tgt = null; mv = []
            for (var i = 0; i < list.length; i++) list[i].dragging = false
            if (t && t.dragging) { t.dragging = false; t.dragMoved(-1, -1) }
        }
        onDoubleClicked: m => { if (m.button === Qt.LeftButton) host.openRequested(host.uid) }
        onWheel: wh => {
            var s = Math.max(0.5, Math.min(2.5, host.k + (wh.angleDelta.y > 0 ? 0.05 : -0.05)))
            host.rescaled(host.uid, Math.round(s * 100) / 100)
        }
    }

    // the corner dot: drag it to resize
    Rectangle {
        id: dot
        visible: host.editing && host.selected && !host.linked
        z: 60
        width: 16; height: 16; radius: 8
        x: host.width - 8; y: host.height - 8
        scale: 1 / Math.max(0.2, host.viewScale)
        color: host.pal.accent
        border.width: 2
        border.color: host.pal.bg
        MouseArea {
            anchors.fill: parent
            anchors.margins: -6
            cursorShape: Qt.SizeFDiagCursor
            property real baseW: 1
            onPressed: { host.pinX = host.x - host.extL; host.pinY = host.y; host.liveScale = host.k; host.resizing = true }
            onPositionChanged: m => {
                if (!pressed) return
                var p = mapToItem(host.parent, m.x, m.y)
                var s = (p.x - host.x) / Math.max(1, host.width / Math.max(0.01, host.k))     // the width at size 1
                host.liveScale = Math.max(0.5, Math.min(2.5, Math.round(s * 20) / 20))
            }
            onReleased: { host.rescaled(host.uid, host.liveScale); host.resizing = false }
        }
    }

    // the name and the small buttons next to a picked widget (kept the same size whatever the widget's size).
    // They sit above the widget, but a widget at the top of the screen has no room there (the row went past the screen edge, or under
    // the bar / border, and could not be seen or clicked): then they sit BELOW it. Sideways they are pushed back inside the free area
    // (past the margin / border) when the widget is near the right edge. topInset / bottomInset already include the border and the bar.
    // ---- the styles of this widget, under (or over) its name chip: pick one without opening the builder; the last chip opens the builder
    property bool styleOpen: false
    onSelectedChanged: if (!selected) styleOpen = false
    Flow {
        id: styleRow
        visible: host.editing && host.selected && host.styleOpen && !host.menus
        z: 61
        spacing: 6
        width: Math.min(host.screenW - 2 * host.margin, 460)
        readonly property var styles: host.item ? WD.styleList(host.item.type) : []
        readonly property string current: host.item ? WD.styleOf(host.item) : ""
        readonly property bool above: !chipRow.below && !chipRow.inside
        x: chipRow.x
        y: above ? chipRow.y - height - 6 : chipRow.y + chipRow.height + 6
        Repeater {
            model: styleRow.styles
            Rectangle {
                required property var modelData
                readonly property bool on: modelData[0] === styleRow.current
                height: 26; width: lbl.implicitWidth + 20; radius: 13
                color: on ? Qt.alpha(host.pal.accent, 0.92) : Qt.alpha(host.pal.bg, 0.92)
                border.width: 1; border.color: on ? "transparent" : host.pal.textFaint
                Text { id: lbl; anchors.centerIn: parent; text: modelData[1]; font.pixelSize: 12; font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; renderTypeQuality: Text.VeryHighRenderTypeQuality; color: on ? host.pal.bg : host.pal.text }
                transform: PressShrink { pal: host.pal; area: styleMa }
                PressTint { pal: host.pal; area: styleMa }
                MouseArea { hoverEnabled: true; id: styleMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: host.styleRequested(host.uid, modelData[0]) }
            }
        }
        Rectangle {
            height: 26; width: moreT.implicitWidth + 20; radius: 13
            color: Qt.alpha(host.pal.bg, 0.92); border.width: 1; border.color: host.pal.textFaint
            Text { id: moreT; anchors.centerIn: parent; text: "More options"; font.pixelSize: 12; font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; renderTypeQuality: Text.VeryHighRenderTypeQuality; color: host.pal.text }
            transform: PressShrink { pal: host.pal; area: moreStyleMa }
            PressTint { pal: host.pal; area: moreStyleMa }
            MouseArea { hoverEnabled: true; id: moreStyleMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { host.styleOpen = false; host.openRequested(host.uid) } }
        }
    }
    Row {
        id: chipRow
        visible: host.editing && host.selected && !host.menus
        z: 60
        spacing: 6
        readonly property real kk: 1
        // on screen the row is `height` + 8 px tall (the 1/k scale cancels the widget's own scale)
        readonly property bool fitsAbove: host.y - (height + 8) >= host.topInset
        readonly property bool fitsBelow: host.y + host.vh + 8 + height <= host.screenH - host.bottomInset
        readonly property bool below: !fitsAbove && fitsBelow
        // when it fits neither way (a tall widget filling the area) it goes inside the widget's top edge instead of off screen
        readonly property bool inside: !fitsAbove && !fitsBelow
        // shift, in screen px, that keeps the row between the left margin and the right margin
        readonly property real shiftPx: Math.max(-(host.x - host.margin), Math.min(0, host.screenW - host.margin - host.x - width))
        x: shiftPx / kk
        y: below ? (host.height + 8 / kk) : (inside ? 8 / kk : -(height + 8) / kk)
        scale: 1 / kk
        transformOrigin: Item.TopLeft
        Rectangle {
            height: 26; width: nameT.implicitWidth + 20; radius: 13
            color: Qt.alpha(host.pal.bg, 0.92); border.width: 1; border.color: Qt.alpha(host.pal.accent, 0.6)
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; renderTypeQuality: Text.VeryHighRenderTypeQuality; id: nameT; anchors.centerIn: parent; text: WD.nameOf(host.type) + (host.linked ? "  ·  linked to " + WD.nameOf(host.linkHost.type) : ""); color: host.pal.text; font.family: host.pal.uiFont; font.pixelSize: 12; font.weight: Font.Medium }
        }
        Rectangle {
            height: 26; width: styleT.implicitWidth + 20; radius: 13
            color: Qt.alpha(host.pal.accent, 0.9)
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; renderTypeQuality: Text.VeryHighRenderTypeQuality; id: styleT; anchors.centerIn: parent; text: "Style"; color: host.pal.bg; font.family: host.pal.uiFont; font.pixelSize: 12; font.weight: Font.Medium }
            transform: PressShrink { pal: host.pal; area: editStyleMa }
            PressTint { pal: host.pal; area: editStyleMa }
            MouseArea { hoverEnabled: true; id: editStyleMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: host.styleOpen = !host.styleOpen }
        }
        Rectangle {
            height: 26; width: offT.implicitWidth + 20; radius: 13
            color: host.off ? Qt.alpha(host.pal.warn, 0.92) : Qt.alpha(host.pal.bg, 0.92)
            border.width: 1; border.color: host.pal.textFaint
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; renderTypeQuality: Text.VeryHighRenderTypeQuality; id: offT; anchors.centerIn: parent; text: host.off ? "Switch on" : "Switch off"; color: host.off ? host.pal.bg : host.pal.text; font.family: host.pal.uiFont; font.pixelSize: 12; font.weight: Font.Medium }
            transform: PressShrink { pal: host.pal; area: offMa }
            PressTint { pal: host.pal; area: offMa }
            MouseArea { hoverEnabled: true; id: offMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: host.toggleOffRequested(host.uid) }
        }
        Rectangle {
            height: 26; width: 26; radius: 13
            color: Qt.alpha(host.pal.bad, 0.9)
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; renderTypeQuality: Text.VeryHighRenderTypeQuality; anchors.centerIn: parent; text: "✕"; color: host.pal.bg; font.family: host.pal.uiFont; font.pixelSize: 12; font.weight: Font.DemiBold }
            transform: PressShrink { pal: host.pal; area: removeMa }
            PressTint { pal: host.pal; area: removeMa }
            MouseArea { hoverEnabled: true; id: removeMa; anchors.fill: parent; anchors.margins: -3; cursorShape: Qt.PointingHandCursor; onClicked: host.removeRequested(host.uid) }
        }
    }
}
