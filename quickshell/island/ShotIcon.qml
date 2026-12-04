import QtQuick
import QtQuick.Shapes

// The screenshot menu's icons: the same line icons as the approved pill-bar design, drawn from SVG paths on a 24 x 24 grid
// (no icon font needed). `dash` paths are drawn dashed (the little selection inside the Region icon).
Item {
    id: ic
    property string name: "region"
    property color color: "white"
    property real size: 22
    property real lineW: 1.6
    width: size; height: size

    readonly property var set: ({
        region: [{ d: "M4 9 L4 6 A2 2 0 0 1 6 4 L9 4 M15 4 L18 4 A2 2 0 0 1 20 6 L20 9 M20 15 L20 18 A2 2 0 0 1 18 20 L15 20 M9 20 L6 20 A2 2 0 0 1 4 18 L4 15" },
                 { d: "M9.5 8.5 L14.5 8.5 A1 1 0 0 1 15.5 9.5 L15.5 14.5 A1 1 0 0 1 14.5 15.5 L9.5 15.5 A1 1 0 0 1 8.5 14.5 L8.5 9.5 A1 1 0 0 1 9.5 8.5 Z", dash: true }],
        window: [{ d: "M6 5 L18 5 A2.5 2.5 0 0 1 20.5 7.5 L20.5 16.5 A2.5 2.5 0 0 1 18 19 L6 19 A2.5 2.5 0 0 1 3.5 16.5 L3.5 7.5 A2.5 2.5 0 0 1 6 5 Z" },
                 { d: "M3.5 9 L20.5 9" }],
        full:   [{ d: "M5 5 L19 5 A2 2 0 0 1 21 7 L21 15 A2 2 0 0 1 19 17 L5 17 A2 2 0 0 1 3 15 L3 7 A2 2 0 0 1 5 5 Z" },
                 { d: "M9 20 L15 20 M12 17 L12 20" }],
        copy:   [{ d: "M11 8.5 L17 8.5 A2.5 2.5 0 0 1 19.5 11 L19.5 17 A2.5 2.5 0 0 1 17 19.5 L11 19.5 A2.5 2.5 0 0 1 8.5 17 L8.5 11 A2.5 2.5 0 0 1 11 8.5 Z" },
                 { d: "M15.5 8.5 L15.5 6.5 A2 2 0 0 0 13.5 4.5 L6.5 4.5 A2 2 0 0 0 4.5 6.5 L4.5 13.5 A2 2 0 0 0 6.5 15.5 L8.5 15.5" }],
        save:   [{ d: "M12 4 L12 14 M8 10.5 L12 14.5 L16 10.5 M5 19 L19 19" }],
        both:   [{ d: "M12 3 L12 11 M9 8 L12 11 L15 8" },
                 { d: "M11 13 L16 13 A2 2 0 0 1 18 15 L18 19 A2 2 0 0 1 16 21 L11 21 A2 2 0 0 1 9 19 L9 15 A2 2 0 0 1 11 13 Z" },
                 { d: "M6 17 L6 15.5 A2 2 0 0 1 8 13.5" }],
        text:   [{ d: "M5 7 L5 5.5 L19 5.5 L19 7 M12 5.5 L12 18.5 M9.5 18.5 L14.5 18.5" }],
        discover: [{ d: "M3.5 12 A8.5 8.5 0 1 1 20.5 12 A8.5 8.5 0 1 1 3.5 12 Z" }, { d: "M15.5 8.5 L13.5 13.5 L8.5 15.5 L10.5 10.5 Z" }],
        look:   [{ d: "M12 3.5 C15.5 7.5 18 10.3 18 13.5 A6 6 0 0 1 6 13.5 C6 10.3 8.5 7.5 12 3.5 Z" }],
        desk:   [{ d: "M5.5 5 L18.5 5 A2 2 0 0 1 20.5 7 L20.5 14 A2 2 0 0 1 18.5 16 L5.5 16 A2 2 0 0 1 3.5 14 L3.5 7 A2 2 0 0 1 5.5 5 Z" }, { d: "M9 20 L15 20 M12 16 L12 20" }],
        bar:    [{ d: "M6 4.5 L18 4.5 A2.5 2.5 0 0 1 20.5 7 L20.5 17 A2.5 2.5 0 0 1 18 19.5 L6 19.5 A2.5 2.5 0 0 1 3.5 17 L3.5 7 A2.5 2.5 0 0 1 6 4.5 Z" }, { d: "M3.5 9 L20.5 9" }],
        bell:   [{ d: "M6 16.5 L6 11 A6 6 0 0 1 18 11 L18 16.5 L19.5 18 L4.5 18 Z M10 20.5 L14 20.5" }],
        mouse:  [{ d: "M12 3.5 A5 5 0 0 1 17 8.5 L17 15.5 A5 5 0 0 1 7 15.5 L7 8.5 A5 5 0 0 1 12 3.5 Z" }, { d: "M12 3.5 L12 10" }],
        lock:   [{ d: "M7.5 10.5 L16.5 10.5 A2.5 2.5 0 0 1 19 13 L19 18 A2.5 2.5 0 0 1 16.5 20.5 L7.5 20.5 A2.5 2.5 0 0 1 5 18 L5 13 A2.5 2.5 0 0 1 7.5 10.5 Z" }, { d: "M8 10.5 L8 8 A4 4 0 0 1 16 8 L16 10.5" }],
        spark:  [{ d: "M12 3.5 L13.8 8.7 L19 10.5 L13.8 12.3 L12 17.5 L10.2 12.3 L5 10.5 L10.2 8.7 Z" }],
        batt:   [{ d: "M5.5 8 L16.5 8 A2 2 0 0 1 18.5 10 L18.5 14.5 A2 2 0 0 1 16.5 16.5 L5.5 16.5 A2 2 0 0 1 3.5 14.5 L3.5 10 A2 2 0 0 1 5.5 8 Z" }, { d: "M21 11 L21 14" }],
        chip:   [{ d: "M8.5 6.5 L15.5 6.5 A2 2 0 0 1 17.5 8.5 L17.5 15.5 A2 2 0 0 1 15.5 17.5 L8.5 17.5 A2 2 0 0 1 6.5 15.5 L6.5 8.5 A2 2 0 0 1 8.5 6.5 Z" }, { d: "M9.5 3.5 L9.5 6.5 M14.5 3.5 L14.5 6.5 M9.5 17.5 L9.5 20.5 M14.5 17.5 L14.5 20.5 M3.5 9.5 L6.5 9.5 M3.5 14.5 L6.5 14.5 M17.5 9.5 L20.5 9.5 M17.5 14.5 L20.5 14.5" }],
        term:   [{ d: "M5 6.5 L10 12 L5 17.5 M12.5 18 L19 18" }],
        search: [{ d: "M4.5 11 A6.5 6.5 0 1 1 17.5 11 A6.5 6.5 0 1 1 4.5 11 Z" }, { d: "M16 16 L20 20" }],
        pin:    [{ d: "M12 3.5 L14.6 8.8 L20.5 9.7 L16.3 13.8 L17.3 19.6 L12 16.8 L6.7 19.6 L7.7 13.8 L3.5 9.7 L9.4 8.8 Z" }],
        x:      [{ d: "M6 6 L18 18 M18 6 L6 18" }]
    })
    readonly property var parts: set[name] || []
    function dOf(i) { return i < parts.length ? parts[i].d : "" }
    function dashed(i) { return i < parts.length && parts[i].dash === true }

    Shape {
        width: 24; height: 24
        scale: ic.size / 24
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: ic.color; strokeWidth: ic.lineW; fillColor: "transparent"
            capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
            strokeStyle: ic.dashed(0) ? ShapePath.DashLine : ShapePath.SolidLine; dashPattern: [1.2, 1.2]
            PathSvg { path: ic.dOf(0) }
        }
        ShapePath {
            strokeColor: ic.color; strokeWidth: ic.lineW; fillColor: "transparent"
            capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
            strokeStyle: ic.dashed(1) ? ShapePath.DashLine : ShapePath.SolidLine; dashPattern: [1.2, 1.2]
            PathSvg { path: ic.dOf(1) }
        }
        ShapePath {
            strokeColor: ic.color; strokeWidth: ic.lineW; fillColor: "transparent"
            capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
            strokeStyle: ic.dashed(2) ? ShapePath.DashLine : ShapePath.SolidLine; dashPattern: [1.2, 1.2]
            PathSvg { path: ic.dOf(2) }
        }
    }
}
