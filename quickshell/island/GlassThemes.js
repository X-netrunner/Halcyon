.pragma library

// The look of the "Glass search" launcher (SpotlightHost.qml: window, dim, card; Launcher.qml: pill, rows): "Haze", picked on 2026-11-30 and made compact the same day (it was 720 px wide with a 64 px pill)
// from six drafts (frost, aurora, obsidian, crystal, neon, haze). Only numbers and names, no colour: every colour still comes from the wallpaper.
//
//   width / top / radius / pad   card width, its top edge as a fraction of the screen height, corner radius, the padding inside the card
//   bodyAlpha / bodyAccent       how solid the card is, and how much of the accent is mixed into it
//   wash                         a soft accent gradient from the top of the card (0 = none)
//   dim / dimAccent              the dim over the whole screen. Hyprland blurs where the layer is above the `island-spotlight` rule's
//                                alpha (0.25 in hyprland/rules.lua): dim >= 0.30 frosts the whole screen
//   border / borderA             hair = the neutral hairline | accent | light | glow
//   pillH / pillR / pillPx       the search pill: height, corner radius, text size
//   pillFill                     field = the usual box | clear = a faint wash | none = no box, only a line under it
//   rowH / rowGap / rowR         one result row: height, gap between rows, corner radius
//   sel / selTone                how the chosen row shows (tint | soft | bar | outline) in accent or neutral tone
//   iconPx / tile / tileR        icon size, and the size of a rounded tile behind it (0 = no tile)
//   sub / enter                  the second line and the Enter hint on the chosen row
//   mag                          the magnifier in the pill: accent | muted

var theme = {
    id: "haze",
    width: 540, top: 0.22, radius: 24, pad: 14,
    bodyAlpha: 0.78, bodyAccent: 0, wash: 0,
    dim: 0.38, dimAccent: 0,
    border: "hair", borderA: 0.30,
    pillH: 48, pillR: 16, pillPx: 17, pillFill: "none", mag: "muted",
    rowH: 50, rowGap: 2, rowR: 14, sel: "soft", selTone: "neutral",
    iconPx: 30, tile: 0, tileR: 10,
    sub: true, enter: false
}

function get() { return theme }
