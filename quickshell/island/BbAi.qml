import QtQuick
import "BarAi.js" as AI

// Part of the bar builder window (BarBuilderWindow.qml). `bb` is that window.
// Ask a model on this machine (Ollama) in your own words. It picks from a fixed list of bar actions (BarAi.js); the change is
// applied like any other, so Ctrl+Z takes it back. Nothing is contacted until this panel is opened.
Column {
    id: ai
    required property var bb
    property string host: "http://127.0.0.1:11434"
    property var models: []
    property string model: ""
    property bool busy: false
    property string note: ""
    property var xhr: null
    spacing: 8

    onVisibleChanged: if (visible) refresh(); else stop()

    function refresh() {
        var x = new XMLHttpRequest()
        x.onreadystatechange = function () {
            if (x.readyState !== XMLHttpRequest.DONE) return
            var list = []
            try { list = JSON.parse(x.responseText).models || [] } catch (e) {}
            ai.models = list.map(function (m) { return m.name })
            if (ai.models.indexOf(ai.model) < 0) ai.model = AI.pickModel(list)
            ai.note = x.status !== 200 ? "Ollama is not answering. Start it, then open this again." : (ai.model === "" ? "Ollama has no chat model. Pull one first." : "")
        }
        x.open("GET", host + "/api/tags"); x.send()
    }
    function stop() {
        giveUp.stop()
        var x = xhr
        xhr = null; busy = false
        if (x) x.abort()
    }
    function ask(text) {
        if (busy || model === "" || String(text).trim() === "") return
        var before = JSON.stringify(bb.baseCur)
        var body = AI.request(model, bb.cur, bb.smartCtx(), text)
        busy = true; note = "Thinking… the first answer is slower while the model loads."
        send(body, before, true)
    }
    function send(body, before, retry) {
        var x = new XMLHttpRequest()
        xhr = x
        x.onreadystatechange = function () {
            if (x.readyState !== XMLHttpRequest.DONE || ai.xhr !== x) return
            // a model that cannot "think" may refuse the switch: ask again without it
            if (x.status === 400 && retry) { delete body.think; ai.send(body, before, false); return }
            ai.xhr = null; ai.busy = false; giveUp.stop()
            var out = null
            try { out = AI.parse(JSON.parse(x.responseText).message.content) } catch (e) {}
            if (x.status !== 200 || !out) { ai.note = x.status !== 200 ? "Ollama could not answer (" + (x.status || "no connection") + ")." : "That answer made no sense. Try other words or another model."; return }
            if (JSON.stringify(ai.bb.baseCur) !== before) { ai.note = "You changed the bar meanwhile, so nothing was applied. Ask again."; return }
            var r = AI.run(ai.bb.baseCur, out.actions, ai.bb.smartCtx())
            if (r.done.length) { ai.bb.apply(r.layout, "AI: " + r.done.join(", ")); ai.note = "Done: " + r.done.join(", ") + ". Ctrl+Z takes it back." }
            else ai.note = "Nothing to change. " + String(out.why || "").slice(0, 200)
        }
        x.open("POST", host + "/api/chat")
        x.setRequestHeader("Content-Type", "application/json")
        x.send(JSON.stringify(body))
        giveUp.restart()
    }
    Timer { id: giveUp; interval: 90000; onTriggered: { ai.stop(); ai.note = "No answer after 90 seconds. Try a smaller model." } }

    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; width: parent.width; wrapMode: Text.WordWrap; text: "Say what you want changed. It stays on this machine."; color: ai.bb.pal.muted; font.family: ai.bb.pal.uiFont; font.pixelSize: ai.bb.pal.tCap }
    Chip {
        visible: ai.model !== ""
        pal: ai.bb.pal; implicitHeight: 28; maxLabel: ai.width - 40
        label: ai.model
        tip: "Click for the next model"
        onClicked: ai.model = ai.models[(ai.models.indexOf(ai.model) + 1) % ai.models.length]
    }
    Rectangle {
        width: parent.width; height: 38; radius: 10
        color: Qt.alpha(ai.bb.pal.surface, 0.8)
        border.width: 1
        border.color: field.activeFocus ? ai.bb.pal.accent : ai.bb.pal.lineSoft
        TextInput { font.hintingPreference: Font.PreferNoHinting
            id: field
            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            color: ai.bb.pal.text; font.family: ai.bb.pal.uiFont; font.pixelSize: ai.bb.pal.tBody
            onAccepted: ai.ask(text)
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.verticalCenter: parent.verticalCenter; visible: field.text === ""; text: "Make the visualizer longer"; color: ai.bb.pal.muted; font.family: field.font.family; font.pixelSize: field.font.pixelSize }
        }
    }
    Row {
        spacing: 8
        Chip { pal: ai.bb.pal; implicitHeight: 28; on: true; label: ai.busy ? "Stop" : "Ask"; onClicked: ai.busy ? (ai.stop(), ai.note = "Stopped.") : ai.ask(field.text) }
        Chip { visible: !ai.busy; pal: ai.bb.pal; implicitHeight: 28; label: "Make it look better"; onClicked: ai.ask("Make it look better: clock centred, sides balanced, nothing cramped.") }
    }
    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; visible: text !== ""; width: parent.width; wrapMode: Text.WordWrap; text: ai.note; color: ai.bb.pal.text; font.family: ai.bb.pal.uiFont; font.pixelSize: ai.bb.pal.tCap }
}
