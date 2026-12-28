import QtQuick
import QtQuick.Shapes
import "BarLayout.js" as BL

// Part of the bar builder window (BarBuilderWindow.qml). `bb` is that window.
// The preview: the bar as it will look on the desktop. The top strip of your own wallpaper (a soft gradient while there is none) with the bar
// drawn on the edge it is set to, in its real shape (Notch / Island / Rail and the rail looks), with the real elements and the real
// spacing, room and stretch. It follows every drag on the grid below it. On a split bar each capsule can be dragged along the edge here.
Rectangle {
    id: pv
    required property var bb

    radius: bb.pal.rLg
    clip: true
    border.width: bb.pal.calm ? 0 : 1
    border.color: bb.pal.lineTint
    // the soft stand-in while there is no wallpaper (or it has not loaded yet)
    gradient: Gradient {
        GradientStop { position: 0.0; color: Qt.alpha(pv.bb.pal.accent, 0.30) }
        GradientStop { position: 1.0; color: Qt.darker(pv.bb.pal.bg, 1.35) }
    }

    readonly property string side: bb.cur.side
    readonly property bool floating: bb.isl || (bb.rail && (bb.cur.rstyle === "pill" || bb.cur.rstyle === "split"))
    // how far the bar is from the edge of the screen: a floating bar hangs a little in, a notch and a rail touch the edge
    readonly property real gapE: floating ? 14 : 0

    // your wallpaper, cropped to its top strip and decoded at the preview's size (not the real one). Loaded only while the window is open.
    Image {
        id: wall
        anchors.fill: parent
        source: (pv.bb.open && pv.bb.wallpaperPath !== "") ? "file://" + encodeURI(pv.bb.wallpaperPath).replace(/#/g, "%23").replace(/\?/g, "%3F") : ""
        sourceSize.width: Math.max(320, Math.ceil(pv.width * 1.25))
        fillMode: Image.PreserveAspectCrop
        horizontalAlignment: Image.AlignHCenter
        verticalAlignment: Image.AlignTop
        asynchronous: true
        cache: false
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: pv.bb.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
    }
    // a soft glow while there is no wallpaper, as one would have
    Rectangle {
        visible: wall.status !== Image.Ready
        x: pv.width * 0.58; y: -pv.height * 0.35
        width: pv.height * 1.7; height: width; radius: width / 2
        color: Qt.alpha(pv.bb.pal.accent, 0.14)
    }

    function placesFor(len, wl, wc, wr, shift) {
        var split = bb.rail && bb.cur.rstyle === "split"
        var inset = bb.earR + bb.sp.edge + (bb.vert ? 0 : bb.zonePad)
        var air = 2 * (6 + bb.zonePad) + 4
        var at = BL.zonePos(len, inset, wl, wc, wr, shift, split ? bb.cur.off : null, air)
        at.home = BL.zonePos(len, inset, wl, wc, wr, shift, null, air)
        return at
    }

    // one element with its room (and, on a rail with capsules, its capsule): a top / bottom bar
    Component {
        id: slotH
        Item {
            id: ps
            required property string modelData
            readonly property real pad: BL.padOf(pv.bb.cur, modelData)
            readonly property string eid: BL.baseOf(modelData)
            visible: !(eid === "specials" && pv.bb.specOver)
            readonly property bool islands: pv.bb.rail && pv.bb.cur.rstyle === "split" && pv.bb.cur.islands === true
            readonly property bool caps: islands || (pv.bb.rail && pv.bb.cur.caps && pv.bb.cur.rstyle === "capsules" && eid !== "logo" && eid !== "power" && eid !== "music")
            readonly property real air: caps ? pv.bb.rm.capPadH : 0          // the air inside a capsule, as on the real rail (BarSlot.qml)
            width: pm.width + (pad + air) * 2
            height: pv.bb.barH
            Rectangle {
                visible: ps.caps
                anchors.left: parent.left
                anchors.right: parent.right
                y: Math.round((parent.height - height) / 2)
                height: ps.islands ? parent.height : pv.bb.rm.capW
                radius: height / 2
                color: Qt.alpha(pv.bb.pal.text, pv.bb.pal.light ? 0.075 : 0.085)
            }
            BbMock { id: pm; bb: pv.bb; wid: ps.modelData; stretch: BL.stretchOf(pv.bb.cur, ps.modelData) * 2; x: ps.pad + ps.air }
        }
    }
    // the same for a left / right bar: the room is above and below
    Component {
        id: slotV
        Item {
            id: qs
            required property string modelData
            readonly property real pad: BL.padOf(pv.bb.cur, modelData)
            readonly property string eid: BL.baseOf(modelData)
            visible: !(eid === "specials" && pv.bb.specOver)
            width: pv.bb.pvColW
            height: qm.height + pad * 2
            Rectangle {
                visible: pv.bb.rail && pv.bb.cur.caps && pv.bb.cur.rstyle === "capsules" && qs.eid !== "logo" && qs.eid !== "power" && qs.eid !== "music"
                anchors.fill: parent
                anchors.topMargin: 2
                anchors.bottomMargin: 2
                radius: height / 2
                color: Qt.alpha(pv.bb.pal.text, pv.bb.pal.light ? 0.075 : 0.085)
            }
            BbMock { id: qm; bb: pv.bb; wid: qs.modelData; stretch: BL.stretchOf(pv.bb.cur, qs.modelData) * 2; x: 6; y: qs.pad }
        }
    }

    // ---------------------------------------------------------------- a bar on the top or bottom edge
    Item {
        id: hv
        visible: !pv.bb.vert
        readonly property real k: Math.max(0.5, Math.min(1.5, (pv.width - 24) / Math.max(1, pv.bb.pvBodyW)))
        // a rail runs the whole length of the edge; a floating one stops a little short of both ends
        readonly property real bw: pv.bb.rail ? Math.max(pv.bb.pvBodyW, (pv.width - (pv.floating ? 28 : 0)) / k) : pv.bb.pvBodyW
        readonly property real th: pv.bb.rail ? pv.bb.rm.thick : pv.bb.barH
        width: bw * k
        height: th * k
        x: Math.round((pv.width - width) / 2)
        y: pv.side === "bottom" ? pv.height - height - pv.gapE : pv.gapE

        Item {
            id: hb
            scale: hv.k
            transformOrigin: Item.TopLeft
            width: hv.bw
            height: hv.th

            // Island, and the Rail's strip / pill
            Rectangle {
                visible: pv.bb.isl || (pv.bb.rail && pv.bb.cur.rstyle !== "bare" && pv.bb.cur.rstyle !== "split")
                anchors.fill: parent
                radius: (pv.bb.rail && pv.bb.cur.rstyle === "pill") ? pv.bb.barH / 2 : pv.bb.cornR
                color: pv.bb.barFill
                border.width: pv.bb.pal.calm ? 0 : 1
                border.color: pv.bb.pal.line
            }
            // Notch: hangs from the edge with flared corners (turned over on a bottom bar)
            Shape {
                visible: !pv.bb.isl && !pv.bb.rail
                anchors.fill: parent
                rotation: pv.side === "bottom" ? 180 : 0
                transformOrigin: Item.Center
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true
                ShapePath {
                    fillColor: pv.bb.barFill
                    strokeColor: pv.bb.pal.line
                    strokeWidth: 1
                    startX: 0; startY: 0
                    PathArc { x: pv.bb.earR; y: pv.bb.earR; radiusX: pv.bb.earR; radiusY: pv.bb.earR; direction: PathArc.Clockwise }
                    PathLine { x: pv.bb.earR; y: hb.height - pv.bb.cornR }
                    PathArc { x: pv.bb.earR + pv.bb.cornR; y: hb.height; radiusX: pv.bb.cornR; radiusY: pv.bb.cornR; direction: PathArc.Counterclockwise }
                    PathLine { x: hb.width - pv.bb.earR - pv.bb.cornR; y: hb.height }
                    PathArc { x: hb.width - pv.bb.earR; y: hb.height - pv.bb.cornR; radiusX: pv.bb.cornR; radiusY: pv.bb.cornR; direction: PathArc.Counterclockwise }
                    PathLine { x: hb.width - pv.bb.earR; y: pv.bb.earR }
                    PathArc { x: hb.width; y: 0; radiusX: pv.bb.earR; radiusY: pv.bb.earR; direction: PathArc.Clockwise }
                    PathLine { x: 0; y: 0 }
                }
            }

            // left / middle / right
            readonly property var places: pv.placesFor(width, hL.width, hC.width, hR.width, BL.pinShift(pv.bb.cur, pv.bb.widthOf, pv.bb.gapC))
            Repeater {
                model: pv.bb.rail && pv.bb.cur.rstyle === "split" && pv.bb.cur.islands !== true ? [hL, hC, hR] : []
                delegate: Rectangle {
                    required property var modelData
                    visible: modelData.width > 0
                    x: modelData.x - pv.bb.pillEnd
                    width: modelData.width + pv.bb.pillEnd * 2
                    height: hb.height
                    radius: height / 2
                    color: pv.bb.barFill
                }
            }
            Row {
                id: hL
                y: Math.round((hb.height - pv.bb.barH) / 2)
                x: hb.places.left
                height: pv.bb.barH
                spacing: pv.bb.gapL
                Repeater { model: pv.bb.cur.left; delegate: slotH }
            }
            Row {
                id: hC
                y: Math.round((hb.height - pv.bb.barH) / 2)
                x: hb.places.center
                height: pv.bb.barH
                spacing: pv.bb.gapC
                Repeater { model: pv.bb.cur.center; delegate: slotH }
            }
            Row {
                id: hR
                y: Math.round((hb.height - pv.bb.barH) / 2)
                x: hb.places.right
                height: pv.bb.barH
                spacing: pv.bb.gapR
                Repeater { model: pv.bb.cur.right; delegate: slotH }
            }
            Repeater {
                model: [{ z: "left", r: hL }, { z: "center", r: hC }, { z: "right", r: hR }]
                delegate: Item {
                    required property var modelData
                    x: modelData.r.x; y: modelData.r.y; width: modelData.r.width; height: modelData.r.height
                    BbSlide { preview: pv; zone: parent.modelData.z; row: parent.modelData.r; scaleK: hv.k; places: hb.places }
                }
            }
        }
    }

    // ---------------------------------------------------------------- a bar on the left or right edge
    Item {
        id: vv
        visible: pv.bb.vert
        readonly property real k: Math.max(0.3, Math.min(1.4, (pv.height - 24) / Math.max(1, pv.bb.pvBodyH)))
        readonly property real bh: pv.bb.rail ? Math.max(pv.bb.pvBodyH, (pv.height - (pv.floating ? 28 : 0)) / k) : pv.bb.pvBodyH
        readonly property real bwid: pv.bb.pvColW + 12
        width: bwid * k
        height: bh * k
        x: pv.side === "right" ? pv.width - width - pv.gapE : pv.gapE
        y: Math.round((pv.height - height) / 2)

        Item {
            id: vb
            scale: vv.k
            transformOrigin: Item.TopLeft
            width: vv.bwid
            height: vv.bh

            Rectangle {
                visible: !(pv.bb.rail && pv.bb.cur.rstyle === "bare") && !(pv.bb.rail && pv.bb.cur.rstyle === "split")
                anchors.fill: parent
                radius: pv.bb.isl ? Math.min(pv.bb.cornR, 20) : (pv.bb.rail && pv.bb.cur.rstyle === "pill" ? vb.width / 2 : Math.min(pv.bb.cornR, 14))
                color: pv.bb.barFill
                border.width: pv.bb.pal.calm ? 0 : 1
                border.color: pv.bb.pal.line
            }

            readonly property var places: pv.placesFor(height, vT.height, vM.height, vB.height, BL.pinShift(pv.bb.cur, pv.bb.widthOf, pv.bb.gapC))
            Column {
                id: vT
                x: 6
                y: vb.places.left
                spacing: pv.bb.gapL
                Repeater { model: pv.bb.cur.left; delegate: slotV }
            }
            Column {
                id: vM
                x: 6
                y: vb.places.center
                spacing: pv.bb.gapC
                Repeater { model: pv.bb.cur.center; delegate: slotV }
            }
            Column {
                id: vB
                x: 6
                y: vb.places.right
                spacing: pv.bb.gapR
                Repeater { model: pv.bb.cur.right; delegate: slotV }
            }
            Repeater {
                model: [{ z: "left", r: vT }, { z: "center", r: vM }, { z: "right", r: vB }]
                delegate: Item {
                    required property var modelData
                    x: modelData.r.x; y: modelData.r.y; width: modelData.r.width; height: modelData.r.height
                    BbSlide { preview: pv; zone: parent.modelData.z; row: parent.modelData.r; scaleK: vv.k; places: vb.places }
                }
            }
        }
    }
}
