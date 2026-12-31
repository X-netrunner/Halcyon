import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "Greys.js" as Greys

// The Wardrobe: every saved look hangs here as a card (its wallpaper, its name, what it holds). Left / Right (or the wheel, or a
// click on a side card) moves along the rail, Enter or a click on the middle card wears it, and the first card saves how the
// desktop looks right now as a new look. The work is the same as Settings > Appearance > Saved themes (scripts/halcyon-looks.py:
// wallpaper, desktop and lock widgets with their styles and settings, colours, bar and panel styles, effects).
//
// Wearing a look is animated: two doors slide shut over the screen (each carrying half of the new wallpaper), the look is put on
// behind them, and the doors swing open on the new desktop.
//   SUPER + ALT + O, `quickshell ipc call island wardrobe`, or ">wardrobe" in the launcher.   Esc closes it.
Scope {
    id: root
    Pending { id: pend }
    property var pal
    property var env                         // the shell: its fxRun() starts the script after writing any waiting settings
    property bool blurOn: true
    property bool open: false
    property bool linger: false
    Connections { target: root; function onOpenChanged() { if (!root.open) { root.linger = true; lingerT.restart() } } }
    Timer { id: lingerT; interval: (root.pal ? root.pal.dSlow : 500) + 120; onTriggered: root.linger = false }

    // ---- the saved looks
    readonly property string script: Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-looks.py"
    readonly property string currentFile: Quickshell.env("HOME") + "/.local/state/island/look-current"
    property var looks: []
    property string current: ""
    property var parts: [["wallpaper", "Wallpaper"], ["widgets", "Widgets"], ["colours", "Colours"], ["bar", "Bar & panels"], ["effects", "Effects"]]
    property var picked: ({ wallpaper: true, widgets: true, colours: true, bar: true, effects: true })
    readonly property string partsArg: { var a = []; for (var i = 0; i < parts.length; i++) if (picked[parts[i][0]]) a.push(parts[i][0]); return a.join(",") }
    property string confirmDelete: ""
    property string msg: ""

    // card 0 is "save this look"; the saved looks follow
    readonly property var items: [{ newCard: true, id: "", name: "", wallpaper: "", parts: [], info: "" }].concat(looks.map(function (l) { l.newCard = false; return l }))
    property int index: 1                    // the card in the middle (1 = the first saved look; 0 when there are none)
    property real view: 1                    // the same, as a number that glides (the rail slides with it)
    Behavior on view { NumberAnimation { duration: root.pal ? root.pal.dSlow : 500; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal ? root.pal.curveSoft : [0.22, 1, 0.36, 1, 1, 1] } }
    readonly property var mid: items[Math.max(0, Math.min(items.length - 1, index))]
    function go(n) { if (phase !== "browse") return; index = Math.max(0, Math.min(items.length - 1, n)); view = index; confirmDelete = "" }

    function refresh() { listProc.running = false; listProc.running = true }
    Process {
        id: listProc
        command: ["python3", root.script, "list", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var d = JSON.parse(text)
                    root.looks = (d.looks || []).filter(function (l) { return l.id !== pend.key })
                    root.current = d.current || ""
                    // first time: land on the look that is on now (or the first one); later: stay on the same card
                    if (root.placeOnNext) {
                        root.placeOnNext = false
                        var at = -1
                        for (var i = 0; i < root.looks.length; i++) if (root.looks[i].id === (root.focusId !== "" ? root.focusId : root.current)) at = i
                        root.index = at >= 0 ? at + 1 : (root.looks.length > 0 ? 1 : 0)
                        root.view = root.index
                        root.focusId = ""
                    } else root.index = Math.max(0, Math.min(root.looks.length, root.index))
                } catch (e) { /* keep the cards that are shown */ }
            }
        }
    }
    property bool placeOnNext: false
    property string focusId: ""
    Timer { id: laterT; interval: 1500; onTriggered: root.refresh() }

    function show() {
        if (phase !== "browse") return
        msg = ""; confirmDelete = ""; placeOnNext = true; focusId = ""
        refresh(); open = true
    }
    function hide() { if (phase === "browse") open = false }
    function toggle() { if (open) hide(); else show() }

    function saveNew(name) {
        var n = name.trim()
        if (n === "" || partsArg === "") return
        env.fxRun(["look", "save", n, "--parts", partsArg, "--no-reload"])
        msg = "Saved \u201c" + n + "\u201d"
        placeOnNext = true
        focusId = n.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "").substring(0, 48)
        laterT.restart()
    }
    function updateMid() {
        if (!mid || mid.newCard) return
        env.fxRun(["look", "save", mid.name, "--parts", mid.parts.join(","), "--no-reload"])
        msg = "Updated \u201c" + mid.name + "\u201d with the way it looks now"
        laterT.restart()
    }
    function deleteMid() {
        if (!mid || mid.newCard) return
        var id = mid.id
        pend.flush()
        var old = looks
        looks = looks.filter(function (l) { return l.id !== id })
        index = Math.max(0, index - 1); view = index
        pend.ask(id, "Look deleted",
            function () { env.fxRun(["look", "delete", id]); laterT.restart() },
            function () { root.looks = old })
    }

    // ---- wearing a look: doors close -> the look goes on behind them -> doors open
    property string phase: "browse"          // browse | closing | waiting | opening
    property real doors: 0                   // 0 = open (nothing covers the screen), 1 = shut
    property string wearName: ""
    property string wearPic: ""
    readonly property int doorMs: Math.round((pal ? pal.dSlow : 500) * 1.1)
    Behavior on doors { enabled: root.phase !== "browse"; NumberAnimation { duration: root.doorMs; easing.type: Easing.BezierSpline; easing.bezierCurve: root.phase === "opening" ? (root.pal ? root.pal.curveDecel : [0.05, 0.7, 0.1, 1, 1, 1]) : (root.pal ? root.pal.curveEmph : [0.05, 0, 0.13, 0.06, 0.17, 0.4, 0.21, 0.82, 0.25, 1, 1, 1]) } }

    property string wearId: ""
    function wear(it) {
        if (phase !== "browse" || !it || it.newCard) return
        wearId = it.id; wearName = it.name; wearPic = it.wallpaper
        confirmDelete = ""
        phase = "closing"
        doors = 1
        shutT.interval = doorMs + 80
        shutT.restart()
    }
    Timer {
        id: shutT
        onTriggered: {
            root.phase = "waiting"
            root.env.fxRun(["look", "apply", root.wearId])
            failT.restart()                       // re-wearing the look that is on changes no file: do not wait for one
        }
    }
    FileView {
        path: root.currentFile
        watchChanges: true
        onFileChanged: if (root.phase === "waiting") revealT.restart()
    }
    Timer { id: failT; interval: 3800; onTriggered: if (root.phase === "waiting") revealT.restart() }
    Timer { id: revealT; interval: 800; onTriggered: root.reveal() }
    function reveal() {
        if (phase !== "waiting") return
        failT.stop()
        phase = "opening"
        doors = 0
        doneT.interval = doorMs + 350
        doneT.restart()
    }
    Timer {
        id: doneT
        onTriggered: {
            root.phase = "browse"
            root.current = root.wearId
            root.open = false
            root.refresh()
        }
    }

    LazyLoader {
        active: root.open || root.linger
        PanelWindow {
            id: win
            visible: true
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "island-wardrobe"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Item {
                id: stage
                UndoBar { pal: root.pal; pending: pend; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 8; width: 320; z: 50 }
                anchors.fill: parent
                // the whole room fades with the box; while the doors are shut or opening it stays, so the reveal is seen
                opacity: root.open ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curveFx } }
                focus: root.open
                Keys.onPressed: e => {
                    if (root.phase !== "browse") { e.accepted = true; return }
                    if (e.key === Qt.Key_Escape) { root.hide(); e.accepted = true }
                    else if (e.key === Qt.Key_Left || e.key === Qt.Key_H) { root.go(root.index - 1); e.accepted = true }
                    else if (e.key === Qt.Key_Right || e.key === Qt.Key_L) { root.go(root.index + 1); e.accepted = true }
                    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (root.mid.newCard) nameIn.forceActiveFocus(); else root.wear(root.mid); e.accepted = true }
                    else if (e.key === Qt.Key_Delete) { root.deleteMid(); e.accepted = true }
                }

                // dim; the compositor blurs what is behind (hyprland/rules.lua), Low resource use has no blur so the dim is stronger
                Rectangle { anchors.fill: parent; color: Qt.alpha(root.pal.bg, root.blurOn ? 0.55 : 0.88) }
                MouseArea { anchors.fill: parent; onClicked: root.hide(); onWheel: w => root.go(root.index + (w.angleDelta.y + w.angleDelta.x < 0 ? 1 : -1)) }

                // ---- the rail of cards
                Item {
                    id: rail
                    visible: root.phase === "browse" || root.doors < 0.02
                    opacity: root.phase === "browse" ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: root.pal.dMed } }
                    anchors { left: parent.left; right: parent.right; top: parent.top; bottom: info.top }
                    readonly property real cw: Math.max(180, Math.min(width * 0.2, 300))
                    readonly property real ch: Math.min(cw * 1.38, height * 0.78)
                    readonly property real step: cw * 0.78

                    Repeater {
                        model: root.items
                        delegate: Item {
                            id: card
                            required property var modelData
                            required property int index
                            readonly property real pos: index - root.view            // 0 = in the middle
                            readonly property real ap: Math.abs(pos)
                            readonly property bool isMid: index === root.index
                            readonly property bool isOn: !modelData.newCard && modelData.id === root.current
                            width: rail.cw; height: rail.ch
                            x: rail.width / 2 - width / 2 + pos * rail.step + (pos < 0 ? -1 : pos > 0 ? 1 : 0) * Math.min(ap, 1) * rail.cw * 0.28     // the middle card gets room
                            y: rail.height / 2 - height / 2 - (isMid ? 6 : 0)
                            z: 100 - ap * 10
                            scale: Math.max(0.55, 1.08 - Math.min(ap, 3) * 0.17)
                            opacity: Math.max(0, 1 - Math.max(0, ap - 0.7) * 0.34)
                            visible: ap < 3.6
                            layer.enabled: true
                            layer.smooth: true
                            layer.samples: 4
                            layer.textureSize: Qt.size(Math.round(width * 2), Math.round(height * 2))
                            transform: Rotation {
                                origin.x: card.width / 2; origin.y: card.height / 2
                                axis { x: 0; y: 1; z: 0 }
                                angle: Math.max(-1, Math.min(1, card.pos)) * -18
                            }

                            // the card: the look's wallpaper, a soft fade at the foot with its name, a ring when it is the one on now
                            Rectangle {
                                id: face
                                anchors.fill: parent
                                radius: 22
                                antialiasing: true
                                color: Qt.alpha(root.pal.surface, 0.9)
                                border.width: 2
                                border.color: card.isOn ? root.pal.accent : card.isMid ? Qt.alpha(root.pal.accent, 0.65) : "transparent"
                                Behavior on border.color { ColorAnimation { duration: root.pal.dFast } }

                                // the picture, cut to the rounded shape with a soft (anti-aliased) mask, like the wallpaper gallery's cards
                                Image {
                                    id: pic
                                    anchors.fill: parent
                                    anchors.margins: face.border.width
                                    visible: false
                                    source: !card.modelData.newCard && card.modelData.wallpaper !== "" ? "file://" + card.modelData.wallpaper : ""
                                    sourceSize: Qt.size(Math.round(rail.cw * 2), Math.round(rail.ch * 2))
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    mipmap: true
                                    smooth: true
                                }
                                Item {
                                    id: picMask
                                    anchors.fill: pic
                                    visible: false
                                    layer.enabled: true
                                    Rectangle { anchors.fill: parent; radius: face.radius - face.border.width; color: "black"; antialiasing: true }
                                }
                                MultiEffect {
                                    anchors.fill: pic
                                    source: pic
                                    visible: pic.source !== ""
                                    maskEnabled: true
                                    maskSource: picMask
                                    maskThresholdMin: 0.5
                                    maskSpreadAtMin: 1.0
                                    opacity: pic.status === Image.Ready ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: 240 } }
                                }
                                // no wallpaper in this look: the accent washes the card instead
                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: face.border.width
                                    radius: face.radius - face.border.width
                                    antialiasing: true
                                    visible: !card.modelData.newCard && card.modelData.wallpaper === ""
                                    gradient: Gradient {
                                        GradientStop { position: 0; color: Qt.alpha(root.pal.accent, 0.35) }
                                        GradientStop { position: 1; color: Qt.alpha(root.pal.surface, 0.95) }
                                    }
                                }
                                // the "save this look" card
                                Column {
                                    visible: card.modelData.newCard
                                    anchors.centerIn: parent
                                    spacing: 8
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: "+"
                                        color: root.pal.accent
                                        font.family: root.pal.uiFont; font.pixelSize: 64; font.weight: Font.Light
                                    }
                                }
                                // the look that is on now: a small dot
                                Rectangle {
                                    visible: card.isOn
                                    anchors { left: parent.left; top: parent.top; margins: 14 }
                                    width: 10; height: 10; radius: 5; antialiasing: true
                                    color: root.pal.accent
                                }
                            }
                            MouseArea {
                                PressTint { pal: root.pal; area: parent }
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: {
                                    if (!card.isMid) root.go(card.index)
                                    else if (card.modelData.newCard) nameIn.forceActiveFocus()
                                    else root.wear(card.modelData)
                                }
                                onWheel: w => root.go(root.index + (w.angleDelta.y + w.angleDelta.x < 0 ? 1 : -1))
                            }
                        }
                    }
                }

                // ---- under the rail: the name, what it holds, and the actions (or the form that saves a new look)
                Column {
                    id: info
                    visible: rail.visible
                    opacity: rail.opacity
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Math.max(40, parent.height * 0.07) }
                    width: Math.min(parent.width - 80, 720)
                    spacing: 12

                    // a saved look
                    Column {
                        visible: !root.mid.newCard
                        width: parent.width
                        spacing: 4
                        Text {
                            width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                            text: root.mid.name
                            color: root.pal.text
                            font.family: root.pal.uiFont; font.pixelSize: 30; font.weight: Font.Light
                        }
                        Text {
                            width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                            visible: text !== ""
                            text: root.mid.info
                            color: root.pal.muted
                            font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody
                        }
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 8
                            topPadding: 8
                            Chip { pal: root.pal; label: "Wear it"; primary: true; onClicked: root.wear(root.mid) }
                            Chip { pal: root.pal; label: "Update"; tip: "Save the way it looks now over this look"; onClicked: root.updateMid() }
                            Chip { pal: root.pal; danger: true; label: "Delete"; onClicked: root.deleteMid() }
                        }
                    }

                    // the new-look form
                    Column {
                        visible: root.mid.newCard
                        width: parent.width
                        spacing: 8
                        Text {
                            width: parent.width; horizontalAlignment: Text.AlignHCenter
                            text: root.looks.length === 0 ? "Your wardrobe is empty" : ""
                            visible: text !== ""
                            color: root.pal.muted; wrapMode: Text.WordWrap
                            font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody
                        }
                        Rectangle {
                            width: Math.min(parent.width, 420); height: 40; radius: 20
                            anchors.horizontalCenter: parent.horizontalCenter
                            color: root.pal.fillHover
                            border.width: nameIn.activeFocus ? 1 : 0
                            border.color: root.pal.accent
                            TextInput {
                                id: nameIn
                                anchors { fill: parent; leftMargin: 18; rightMargin: 18 }
                                verticalAlignment: TextInput.AlignVCenter
                                clip: true; maximumLength: 40
                                color: root.pal.text
                                selectionColor: Qt.alpha(root.pal.accent, 0.4)
                                font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody
                                font.hintingPreference: Font.PreferNoHinting
                                Keys.onReturnPressed: { root.saveNew(text); text = "" }
                                Keys.onEscapePressed: { text = ""; stage.forceActiveFocus() }
                                Text { anchors.verticalCenter: parent.verticalCenter; visible: nameIn.text === ""; text: "Forest night, Work, Minimal ..."; color: root.pal.muted; font: nameIn.font }
                            }
                        }
                        Item {
                            width: parent.width; height: 36
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 8
                                Repeater {
                                    model: root.parts
                                    delegate: Chip {
                                        required property var modelData
                                        pal: root.pal
                                        label: modelData[1]
                                        on: !!root.picked[modelData[0]]
                                        onClicked: { var p = {}; for (var k in root.picked) p[k] = root.picked[k]; p[modelData[0]] = !p[modelData[0]]; root.picked = p }
                                    }
                                }
                            }
                        }
                        Chip {
                            anchors.horizontalCenter: parent.horizontalCenter
                            pal: root.pal; label: "Save this look"; primary: true
                            opacity: nameIn.text.trim() !== "" && root.partsArg !== "" ? 1 : 0.45
                            onClicked: { root.saveNew(nameIn.text); nameIn.text = "" }
                        }
                    }

                    Text {
                        width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                        text: root.msg
                        color: root.pal.accent
                        font.family: root.pal.uiFont; font.pixelSize: root.pal.tSmall
                    }
                }
            }

            // ---- the doors: they shut over everything (also over the dim), carrying the look that is about to be put on
            Item {
                id: doorsLayer
                anchors.fill: parent
                visible: root.doors > 0.001
                readonly property real half: width / 2

                // left door
                Item {
                    id: leftDoor
                    width: doorsLayer.half; height: parent.height
                    x: -doorsLayer.half * (1 - root.doors)
                    clip: true
                    Rectangle { anchors.fill: parent; color: root.pal.bg }
                    Image {
                        x: 0; width: doorsLayer.width; height: parent.height
                        visible: root.wearPic !== ""
                        source: visible ? "file://" + root.wearPic : ""
                        sourceSize: Qt.size(doorsLayer.width, doorsLayer.height)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                    Rectangle { anchors.fill: parent; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0.6; color: "transparent" } GradientStop { position: 1; color: Qt.alpha(Greys.black, 0.45) } } }
                    Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 2; color: Qt.alpha(root.pal.accent, 0.85) }
                    Rectangle { anchors { right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter } width: 5; height: 96; radius: 3; color: Qt.alpha(root.pal.accent, 0.9) }
                }
                // right door
                Item {
                    id: rightDoor
                    width: doorsLayer.half; height: parent.height
                    x: doorsLayer.half + doorsLayer.half * (1 - root.doors)
                    clip: true
                    Rectangle { anchors.fill: parent; color: root.pal.bg }
                    Image {
                        x: -doorsLayer.half; width: doorsLayer.width; height: parent.height
                        visible: root.wearPic !== ""
                        source: visible ? "file://" + root.wearPic : ""
                        sourceSize: Qt.size(doorsLayer.width, doorsLayer.height)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                    Rectangle { anchors.fill: parent; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Qt.alpha(Greys.black, 0.45) } GradientStop { position: 0.4; color: "transparent" } } }
                    Rectangle { anchors { left: parent.left; top: parent.top; bottom: parent.bottom } width: 2; color: Qt.alpha(root.pal.accent, 0.85) }
                    Rectangle { anchors { left: parent.left; leftMargin: 22; verticalCenter: parent.verticalCenter } width: 5; height: 96; radius: 3; color: Qt.alpha(root.pal.accent, 0.9) }
                }
                // the name, once the doors have met
                Column {
                    anchors.centerIn: parent
                    spacing: 4
                    opacity: Math.max(0, (root.doors - 0.85) / 0.15) * (root.phase === "opening" ? 0 : 1)
                    Behavior on opacity { NumberAnimation { duration: root.pal.dFast } }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Putting on"
                        color: Greys.white; opacity: 0.8
                        font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody
                        style: Text.Outline; styleColor: Qt.alpha(Greys.black, 0.5)
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.wearName
                        color: Greys.white
                        font.family: root.pal.uiFont; font.pixelSize: 44; font.weight: Font.Light
                        style: Text.Outline; styleColor: Qt.alpha(Greys.black, 0.5)
                    }
                }
            }
        }
    }
}
