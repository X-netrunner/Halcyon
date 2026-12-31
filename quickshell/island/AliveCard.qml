// Desktop builder > Wallpaper > Alive wallpaper: the switch, strength, what will be downloaded, progress and clean-up.
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: card
    property var pal
    property var alive                    // AliveWallpaper.qml
    property var opt: ({})
    signal put(string key, var value)
    signal putLive(string key, var value)

    readonly property bool on: !!opt && opt.deskAlive === true
    readonly property string phase: alive ? alive.phase : "off"
    readonly property bool working: phase === "busy" || phase === "checking"
    property bool sure: false             // Remove models asks twice
    spacing: 8
    property string sec: ""              // the one open section
    onVisibleChanged: { sure = false; if (visible && alive && on) alive.refreshInfo() }

    function size(b) { return b >= 1e9 ? (b / 1e9).toFixed(1) + " GB" : Math.round(b / 1e6) + " MB" }

    readonly property bool auto: !!opt && opt.deskAliveAuto === true
    readonly property var effects: [["Rain", "deskAliveRain"], ["Snow", "deskAliveSnow"], ["Petals", "deskAlivePetals"], ["Fireflies", "deskAliveFlies"], ["Fog", "deskAliveFog"], ["Fire", "deskAliveFire"], ["Shooting stars", "deskAliveStars"]]
    readonly property string picked: {
        var a = alive ? alive.auto : null
        if (!a) return "Chooses movement and weather for each wallpaper"
        var w = effects.filter(e => a[e[1]] === true).map(e => e[0])
        return "Chosen: swaying tips" + (w.length ? ", " + w.join(", ") : ", no weather") + (a.deskAliveBehind ? ", behind the person" : "")
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        AliveText { pal: card.pal; text: "Alive wallpaper" }
        Toggle { pal: card.pal; on: card.on; busy: card.working; onToggled: card.put("deskAlive", !card.on) }
    }
    AliveText {
        pal: card.pal
        visible: card.on && card.opt && Number(card.opt.deskBlur || 0) > 0
        text: "Movement is off while Blur is above zero."
        color: card.pal.warn
    }

    // ---- ask before anything is downloaded
    AliveText {
        pal: card.pal
        visible: card.on && card.phase === "ask" && !!card.alive.plan
        text: {
            var p = card.alive ? card.alive.plan : null
            if (!p) return ""
            var s = "Found: " + p.hardware.name + (p.hardware.total ? " (" + (p.hardware.free / 1024).toFixed(1) + " of " + (p.hardware.total / 1024).toFixed(1) + " GB VRAM free)" : "")
            s += "\nWill download about " + card.size(p.download) + ": PyTorch for " + p.backend.toUpperCase() + ", Transformers, Pillow"
            if (p.model) s += ", and Depth Anything V2 Small (" + card.size(p.model) + ", Apache-2.0)"
            s += ".\nNeeds about " + card.size(p.disk) + " of disk; " + card.size(p.free) + " free."
            s += "\nPictures stay on this computer."
            if (p.missing) s += "\nInstall first: " + p.missing
            return s
        }
    }
    AliveBtn {
        pal: card.pal
        visible: card.on && card.phase === "ask"
        label: "Download and set up"
        onClicked: card.alive.install()
    }

    // ---- progress
    AliveText {
        pal: card.pal
        visible: card.on && card.working && !!card.alive
        text: {
            if (!card.alive) return ""
            var s = card.alive.stage + (card.alive.message ? ": " + card.alive.message : "")
            if (card.alive.total > 0)
                s += card.alive.unit === "bytes" ? "  " + card.size(card.alive.done) + " of " + card.size(card.alive.total)
                                                 : "  (step " + Math.min(card.alive.total, card.alive.done + 1) + " of " + card.alive.total + ")"
            return s
        }
    }
    RowLayout {
        visible: card.on && card.working
        Layout.fillWidth: true
        spacing: 8
        Rectangle {
            id: bar
            Layout.fillWidth: true
            implicitHeight: 12
            radius: 6
            color: card.pal.fill
            readonly property bool known: !!card.alive && card.alive.total > 0
            Rectangle {
                visible: bar.known
                height: parent.height; radius: parent.radius; color: card.pal.accent
                width: bar.known ? parent.width * Math.min(1, card.alive.done / card.alive.total) : 0
            }
            BusySweep { pal: card.pal; active: card.working && !bar.known }
        }
        AliveBtn { pal: card.pal; label: "Cancel"; onClicked: card.alive.cancel() }
    }

    // ---- result and errors
    RowLayout {
        visible: card.on && (card.phase === "ready" || card.phase === "error" || card.phase === "cancelled" || card.phase === "skipped")
        Layout.fillWidth: true
        spacing: 8
        CheckDraw { pal: card.pal; color: card.pal.good; visible: card.phase === "ready" }
        AliveText { pal: card.pal; text: card.alive ? card.alive.message : ""; color: card.phase === "error" ? card.pal.bad : card.pal.text }
        AliveBtn {
            pal: card.pal
            visible: card.phase !== "skipped"
            label: card.phase === "ready" ? "Redo" : "Retry"
            onClicked: card.phase === "ready" ? card.alive.redo() : card.alive.retry()
        }
    }

    AliveSwitch { visible: card.on; label: "Auto"; note: card.picked; pal: card.pal; set: !!card.opt && card.opt.deskAliveAuto === true; onFlip: card.put("deskAliveAuto", !set) }

    AliveHead {
        pal: card.pal; visible: card.on; text: "Movement"
        open: card.sec === "move"; onToggled: card.sec = open ? "" : "move"
        summary: card.auto ? "Auto" : (card.opt && card.opt.deskAliveMotion === true ? "Swaying tips" : "Off")
    }
    AliveSwitch { visible: card.sec === "move" && card.on && !card.auto; label: "Sway the tips"; note: "Hair, clothing, grass and leaves; water and clouds drift"; pal: card.pal; set: !!card.opt && card.opt.deskAliveMotion === true; onFlip: card.put("deskAliveMotion", !set) }
    NbSlider {
        Layout.fillWidth: true
        visible: card.sec === "move" && card.on
        pal: card.pal; label: "Strength"; from: 0; to: 100; unit: " %"; zeroText: "Still"
        value: card.opt && card.opt.deskAliveStrength !== undefined ? Number(card.opt.deskAliveStrength) : 35
        onPicked: v => card.putLive("deskAliveStrength", v)
    }
    readonly property var offList: (opt && opt.deskAliveOff ? String(opt.deskAliveOff) : "").split(",").filter(s => s !== "")
    readonly property bool motionOn: !!opt && (opt.deskAliveMotion === true || opt.deskAliveAuto === true)
    AliveText {
        pal: card.pal
        visible: card.on && (card.motionOn || card.blinkOn) && card.phase === "askmotion" && !!card.alive
        text: card.alive ? "Will download about " + card.size(card.alive.motionBytes) + ": Grounding DINO tiny and SAM 2.1 tiny + small (Apache-2.0). Pictures stay on this computer." : ""
    }
    AliveBtn {
        pal: card.pal
        visible: card.on && (card.motionOn || card.blinkOn) && card.phase === "askmotion"
        label: "Download movement models"
        onClicked: card.alive.installMotion()
    }
    Image {
        visible: card.sec === "move" && card.on && card.motionOn && !!card.alive && card.alive.types.length > 0
        Layout.fillWidth: true
        Layout.preferredHeight: visible && implicitWidth > 0 ? width * implicitHeight / implicitWidth : 0
        fillMode: Image.PreserveAspectFit
        cache: false
        source: visible ? "file://" + card.alive.previewPath : ""
    }
    Repeater {
        model: card.sec === "move" && card.on && card.motionOn && card.alive ? card.alive.types : []
        delegate: RowLayout {
            id: kind
            required property string modelData
            readonly property var colours: ({ hair: "#ff5a5a", clothing: "#ffb43c", leaves: "#5adc5a", grass: "#bee63c", water: "#3c96ff", clouds: "#e6e6ff", smoke: "#be6eff" })
            readonly property bool moves: card.offList.indexOf(modelData) < 0
            Layout.fillWidth: true
            spacing: 8
            Rectangle { implicitWidth: 10; implicitHeight: 10; radius: 5; color: kind.colours[kind.modelData] }
            AliveText { pal: card.pal; text: kind.modelData.charAt(0).toUpperCase() + kind.modelData.slice(1) }
            Toggle {
                pal: card.pal
                on: kind.moves
                onToggled: card.put("deskAliveOff", (kind.moves ? card.offList.concat([kind.modelData]) : card.offList.filter(n => n !== kind.modelData)).join(","))
            }
        }
    }
    AliveSwitch { visible: card.sec === "move" && card.on && !card.auto; label: "Camera drift"; note: "Moves the whole picture. Can cause motion sickness"; pal: card.pal; set: !!card.opt && card.opt.deskAliveDrift === true; onFlip: card.put("deskAliveDrift", !set) }

    AliveHead {
        pal: card.pal; visible: card.on; text: "Weather and effects"
        open: card.sec === "weather"; onToggled: card.sec = open ? "" : "weather"
        summary: card.effects.filter(e => !!card.opt && card.opt[e[1]] === true).map(e => e[0]).join(", ") || "None"
    }
    GridLayout {
        visible: card.sec === "weather" && card.on && !card.auto
        Layout.fillWidth: true
        columns: 2
        columnSpacing: 8
        rowSpacing: 8
        Repeater {
            model: card.effects
            delegate: Rectangle {
                id: fx
                required property var modelData
                readonly property bool set: !!card.opt && card.opt[modelData[1]] === true
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 36
                radius: card.pal.rSm
                color: set ? (fxMa.containsMouse ? Qt.alpha(card.pal.accent, 0.32) : Qt.alpha(card.pal.accent, 0.24))
                           : (fxMa.containsMouse ? card.pal.fillHover : card.pal.fill)
                border.width: activeFocus ? card.pal.focusRing : 0
                border.color: card.pal.lineFocus
                scale: fxMa.pressed ? 0.97 : 1
                Behavior on color { ColorAnimation { duration: card.pal.dFast } }
                Behavior on scale { NumberAnimation { duration: card.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: card.pal.curve } }
                activeFocusOnTab: true
                Keys.onReturnPressed: card.put(modelData[1], !set)
                Keys.onSpacePressed: card.put(modelData[1], !set)
                Text { anchors.centerIn: parent; text: fx.modelData[0]; color: fx.set ? card.pal.chosenText : card.pal.text; font.family: card.pal.uiFont; font.pixelSize: card.pal.tBody }
                MouseArea { id: fxMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: card.put(fx.modelData[1], !fx.set) }
            }
        }
    }
    AliveSwitch { visible: card.sec === "weather" && card.on && !card.auto; label: "Keep weather behind the person"; note: "Exact with Sway on; otherwise judged from depth"; pal: card.pal; set: !!card.opt && card.opt.deskAliveBehind === true; onFlip: card.put("deskAliveBehind", !set) }
    AliveSwitch { visible: card.sec === "weather" && card.on; label: "React to music"; pal: card.pal; set: !!card.opt && card.opt.deskAliveMusic === true; onFlip: card.put("deskAliveMusic", !set) }

    AliveSwitch { visible: card.sec === "weather" && card.on; label: "Sparkle"; note: "Floating dust and twinkling lights. Uses more GPU"; pal: card.pal; set: !!card.opt && card.opt.deskAliveSparkle === true; onFlip: card.put("deskAliveSparkle", !set) }

    AliveHead {
        pal: card.pal; visible: card.on; text: "Quality"
        open: card.sec === "quality"; onToggled: card.sec = open ? "" : "quality"
        summary: card.alive && card.alive.quality ? card.alive.quality.levels[((card.opt && Number(card.opt.deskAliveQuality)) || card.alive.quality.recommended) - 1].name : ""
    }
    // Quality: drag to pick, read the warning and time, then Apply (it processes the wallpaper again)
    ColumnLayout {
        id: qual
        Layout.fillWidth: true
        visible: card.sec === "quality" && card.on && !!info
        spacing: 6
        readonly property var info: card.alive ? card.alive.quality : null
        readonly property int applied: (card.opt && Number(card.opt.deskAliveQuality)) || (info ? info.recommended : 3)
        property int pick: 0                      // 0 = nothing pending
        readonly property int shown: pick || applied
        readonly property var level: info ? info.levels[shown - 1] : null
        function apply() {
            if (pick === 0 || pick === applied) return
            card.put("deskAliveQuality", pick)
            pick = 0
        }
        function step(to) { pick = Math.max(1, Math.min(4, to)) }
        function time(s) { return s < 90 ? s + " s" : Math.round(s / 60) + " min" }
        AliveText { pal: card.pal; text: qual.level ? "Quality: " + qual.level.name + (qual.shown === qual.info.recommended ? " (best for this computer)" : "") : "" }
        Item {
            id: track
            Layout.fillWidth: true
            Layout.preferredHeight: 48
            readonly property real mid: 14          // centre line of the bar; the names sit under it
            activeFocusOnTab: true
            Accessible.role: Accessible.Slider
            Accessible.name: "Quality"
            Keys.onLeftPressed: qual.step(qual.shown - 1)
            Keys.onRightPressed: qual.step(qual.shown + 1)
            Keys.onPressed: e => {
                if (e.key === Qt.Key_Home) qual.step(1)
                else if (e.key === Qt.Key_End) qual.step(4)
                else return
                e.accepted = true
            }
            Keys.onReturnPressed: qual.apply()
            Keys.onSpacePressed: qual.apply()
            function at(x) { return 1 + Math.round(Math.max(0, Math.min(1, (x - 9) / (width - 18))) * 3) }
            Rectangle { y: track.mid - 3; width: parent.width; height: 6; radius: 3; color: card.pal.lineSoft }
            Rectangle { y: track.mid - 3; width: knob.x + 9; height: 6; radius: 3; color: card.pal.accent }
            // one point per level, its name below; the ring marks the best one for this computer
            Repeater {
                model: 4
                delegate: Item {
                    id: stop
                    required property int index
                    readonly property real cx: 9 + index / 3 * (track.width - 18)
                    readonly property bool best: !!qual.info && qual.info.recommended === index + 1
                    Rectangle {
                        x: stop.cx - width / 2; y: track.mid - height / 2
                        width: stop.best ? 14 : 10; height: width; radius: width / 2
                        color: index < qual.shown ? card.pal.accent : card.pal.lineSoft
                        border.width: stop.best ? 2 : 0
                        border.color: card.pal.text
                    }
                    Text {
                        x: Math.max(0, Math.min(track.width - width, stop.cx - width / 2))
                        y: track.mid + 14
                        text: qual.info ? qual.info.levels[stop.index].name : ""
                        color: card.pal.text
                        opacity: qual.shown === stop.index + 1 ? 1 : 0.6
                        font.family: card.pal.uiFont
                        font.pixelSize: card.pal.tBody
                        font.bold: qual.shown === stop.index + 1
                    }
                }
            }
            Rectangle {
                id: knob
                y: track.mid - height / 2
                x: (qual.shown - 1) / 3 * (track.width - 18)
                width: 18; height: 18; radius: 9; color: card.pal.accent
                border.width: track.activeFocus ? card.pal.focusRing : 0
                border.color: card.pal.primaryText
                scale: qMa.pressed ? 1.15 : 1
                Behavior on x { NumberAnimation { duration: card.pal.dFast } }
                Behavior on scale { NumberAnimation { duration: card.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: card.pal.curve } }
            }
            MouseArea {
                id: qMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                preventStealing: true
                onPressed: e => { track.forceActiveFocus(Qt.MouseFocusReason); qual.pick = track.at(e.x) }
                onPositionChanged: e => { if (pressed) qual.pick = track.at(e.x) }
            }
        }
        AliveText {
            pal: card.pal
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: !qual.level ? "" : (qual.level.measured ? "Last time: about " : "Rough guess, not yet timed here: ") + qual.time(qual.level.seconds) + " per new wallpaper."
                + (qual.shown > qual.info.recommended ? " Above what this computer is suited for: it can run out of memory, fall back to a smaller model, and run hot." : "")
                + (qual.shown < qual.info.recommended ? " Faster, with softer edges." : "")
        }
        AliveBtn {
            pal: card.pal
            visible: qual.pick !== 0 && qual.pick !== qual.applied
            label: "Apply quality"
            onClicked: qual.apply()
        }
    }
    ChipRow {
        drop: true
        Layout.fillWidth: true
        visible: card.sec === "quality" && card.on
        pal: card.pal; label: "Level"; labelWidth: 84
        options: [["auto", "Auto"], ["cpu", "CPU"], ["mid", "GPU 4-6 GB"], ["high", "GPU 8 GB+"]]
        current: (card.opt && card.opt.deskAliveLevel) || "auto"
        onPicked: id => card.put("deskAliveLevel", id)
    }
    AliveHead {
        pal: card.pal; visible: card.on; text: "More"
        open: card.sec === "more"; onToggled: card.sec = open ? "" : "more"
        summary: "Breathing, blinking, storage"
    }
    readonly property bool blinkOn: !!opt && opt.deskAliveBlink === true
    readonly property var eyesOff: (opt && opt.deskAliveEyesOff ? String(opt.deskAliveEyesOff) : "").split(",").filter(s => s !== "")
    RowLayout {
        visible: card.sec === "more" && card.on
        Layout.fillWidth: true
        spacing: 8
        readonly property bool set: !!card.opt && card.opt.deskAliveBreath === true
        AliveText { pal: card.pal; text: "Breathing (experimental)" }
        Toggle { pal: card.pal; on: parent.set; onToggled: card.put("deskAliveBreath", !parent.set) }
    }
    RowLayout {
        visible: card.sec === "more" && card.on
        Layout.fillWidth: true
        spacing: 8
        AliveText { pal: card.pal; text: "Blinking (experimental, needs a GPU)" }
        Toggle { pal: card.pal; on: card.blinkOn; onToggled: card.put("deskAliveBlink", !card.blinkOn) }
    }
    AliveText { pal: card.pal; visible: card.sec === "more" && card.on && card.blinkOn && !!card.alive && card.alive.blinkNote !== ""; text: card.alive ? card.alive.blinkNote : ""; color: card.pal.warn }
    Repeater {
        model: card.sec === "more" && card.on && card.blinkOn && card.alive ? card.alive.people : []
        delegate: ColumnLayout {
            id: who
            required property var modelData
            required property int index
            readonly property string tag: card.alive.eyesKey + ":" + modelData.slot
            readonly property bool blinks: !modelData.why && card.eyesOff.indexOf(tag) < 0
            Layout.fillWidth: true
            spacing: 4
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                AliveText { pal: card.pal; text: who.modelData.why ? "Person " + (who.index + 1) + " does not blink: " + who.modelData.why : "Person " + (who.index + 1) + ": open and closed" }
                Toggle {
                    visible: !who.modelData.why
                    pal: card.pal
                    on: who.blinks
                    onToggled: card.put("deskAliveEyesOff", (who.blinks ? card.eyesOff.concat([who.tag]) : card.eyesOff.filter(n => n !== who.tag)).join(","))
                }
            }
            Image {
                visible: !who.modelData.why
                Layout.fillWidth: true
                Layout.preferredHeight: visible && implicitWidth > 0 ? width * implicitHeight / implicitWidth : 0
                fillMode: Image.PreserveAspectFit
                cache: false
                source: visible ? "file://" + who.modelData.preview : ""
                opacity: who.blinks ? 1 : 0.4
            }
        }
    }
    AliveText { pal: card.pal; visible: card.sec === "more" && card.on; Layout.fillWidth: true; wrapMode: Text.WordWrap; text: "Experimental means not tested yet. It may look wrong, for example the two eyes not matching."; color: card.pal.warn }
    // ---- clean-up (also reachable after switching off, while there is something to remove)
    Pending { id: cachePend }
    UndoBar { Layout.fillWidth: true; pal: card.pal; pending: cachePend }
    RowLayout {
        visible: card.sec === "more" && !!card.alive && !card.working && (card.alive.cacheBytes > 0 || card.alive.modelBytes > 0)
        Layout.fillWidth: true
        spacing: 8
        AliveBtn {
            pal: card.pal
            visible: card.alive && card.alive.cacheBytes > 0 && cachePend.key !== "cache"
            label: "Clear cache (" + card.size(card.alive ? card.alive.cacheBytes : 0) + ")"
            onClicked: cachePend.ask("cache", "Cache cleared", function () { if (card.alive) card.alive.clearCache() }, function () {})
        }
        AliveBtn {
            pal: card.pal
            hold: true
            visible: card.alive && card.alive.modelBytes > 0
            label: card.sure ? "Click again to remove" : "Remove models (" + card.size(card.alive ? card.alive.modelBytes : 0) + ")"
            onConfirmed: {
                card.sure = false
                card.put("deskAlive", false)
                card.alive.removeModels()
            }
            onClicked: {
                if (!card.sure) { card.sure = true; return }
                card.sure = false
                card.put("deskAlive", false)
                card.alive.removeModels()
            }
        }
    }
}
