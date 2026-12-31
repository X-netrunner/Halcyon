import QtQuick
import Quickshell.Io

// "Weather": the temperature and the sky from wttr.in (one small request every 30 minutes while the widget is on the desktop; nothing is
// asked when it is not). Place empty = found by your internet address.   card | compact | big
WBase {
    id: root

    property var cur: null
    property string err: ""
    readonly property bool f: opt("unit", "c") === "f"
    readonly property string place: String(opt("place", "")).trim()

    property bool again: false          // the place changed while a request was running: ask once more when it ends
    function ask() { if (!proc.running) proc.running = true; else again = true }
    onPlaceChanged: { cur = null; err = ""; fails = 0; if (live) ask() }       // the old place's weather must not stay on screen
    Timer { running: root.live; repeat: true; interval: 1800000; triggeredOnStart: true; onTriggered: root.ask() }
    // A failed request (no network yet at login, after a resume, wttr.in busy) is tried again soon: 30 s, 1, 2, 4 ... up to
    // 10 minutes, instead of showing "offline" until the next half-hour round. Back on screen with stale data: ask at once.
    property int fails: 0
    property double gotAt: 0
    function failed(why) { err = why; fails++; retryT.interval = Math.min(600000, 30000 * Math.pow(2, Math.min(fails - 1, 5))); retryT.restart() }
    Timer { id: retryT; repeat: false; onTriggered: if (root.live) root.ask() }
    onLiveChanged: if (live && !proc.running && (cur === null || Date.now() - gotAt > 1800000)) ask()
    Process {
        id: proc
        command: ["curl", "-fsS", "--max-time", "10", "https://wttr.in/" + encodeURIComponent(root.place) + "?format=j1"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "") return                    // nothing came: onExited reports why
                try { root.cur = JSON.parse(text).current_condition[0]; root.err = ""; root.fails = 0; root.gotAt = Date.now() } catch (e) { root.failed("no data") }
            }
        }
        onExited: code => {
            if (code !== 0) root.failed("offline")
            if (root.again) { root.again = false; root.ask() }
        }
    }

    readonly property string desc: cur && cur.weatherDesc && cur.weatherDesc.length ? String(cur.weatherDesc[0].value) : (err !== "" ? err : "…")
    readonly property string temp: cur ? (f ? cur.temp_F : cur.temp_C) + "°" : "--°"
    readonly property string feels: cur ? (f ? cur.FeelsLikeF : cur.FeelsLikeC) + "°" : ""
    readonly property int icon: {
        var d = desc.toLowerCase()
        if (d.indexOf("thunder") >= 0) return 0xF0593
        if (d.indexOf("snow") >= 0 || d.indexOf("sleet") >= 0 || d.indexOf("blizzard") >= 0 || d.indexOf("ice") >= 0) return 0xF0598
        if (d.indexOf("rain") >= 0 || d.indexOf("drizzle") >= 0 || d.indexOf("shower") >= 0) return 0xF0597
        if (d.indexOf("fog") >= 0 || d.indexOf("mist") >= 0 || d.indexOf("haze") >= 0) return 0xF0591
        if (d.indexOf("partly") >= 0) return 0xF0595
        if (d.indexOf("cloud") >= 0 || d.indexOf("overcast") >= 0) return 0xF0590
        return 0xF0599
    }

    implicitWidth: body.item ? body.item.implicitWidth : 150
    implicitHeight: body.item ? body.item.implicitHeight : 60
    Loader {      // first answer not in yet
        id: weatherPlaceholder
        anchors.fill: parent
        active: !!root.pal && root.cur === null && root.err === ""
        sourceComponent: Skeleton { pal: root.pal; radius: root.sz(12) }
    }
    Loader { id: body; visible: !weatherPlaceholder.active; sourceComponent: root.style === "compact" ? compactC : (root.style === "big" ? bigC : (root.style === "whisper" ? whisperC : cardC)) }

    Component {
        id: whisperC
        Column {
            spacing: root.sz(6)
            WLbl { b: root; anchors.horizontalCenter: parent.horizontalCenter; text: root.temp; font.pixelSize: root.fz(64); font.weight: Font.Light }
            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: root.sz(28); height: 1; color: Qt.alpha(root.accent, 0.75) }
            WLbl { b: root; anchors.horizontalCenter: parent.horizontalCenter; text: root.desc.toLowerCase(); color: root.dim; font.pixelSize: root.fz(12); font.letterSpacing: 0 }
        }
    }

    Component {
        id: cardC
        Row {
            spacing: root.sz(14)
            WIco { b: root; text: root.glyph(root.icon); font.pixelSize: root.fz(46); anchors.verticalCenter: parent.verticalCenter }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 0
                WLbl { b: root; text: root.temp; font.pixelSize: root.fz(34); font.weight: Font.Light }
                WLbl { b: root; text: root.desc; color: root.dim; font.pixelSize: root.fz(13) }
                WLbl { b: root; visible: weatherPlaceholder.active || root.cur !== null; text: "feels " + root.feels + "  ·  " + (root.cur ? root.cur.humidity : "") + "% humidity"; color: root.dim; font.pixelSize: root.fz(12) }
            }
        }
    }
    Component {
        id: compactC
        Row {
            spacing: root.sz(8)
            WIco { b: root; text: root.glyph(root.icon); font.pixelSize: root.fz(22); anchors.verticalCenter: parent.verticalCenter }
            WLbl { b: root; text: root.temp; font.pixelSize: root.fz(20); font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
            WLbl { b: root; text: root.desc; color: root.dim; font.pixelSize: root.fz(13); anchors.verticalCenter: parent.verticalCenter }
        }
    }
    Component {
        id: bigC
        Column {
            spacing: 0
            Row {
                spacing: root.sz(10)
                WIco { b: root; text: root.glyph(root.icon); font.pixelSize: root.fz(60); anchors.verticalCenter: parent.verticalCenter }
                WLbl { b: root; text: root.temp; font.pixelSize: root.fz(76); font.weight: Font.Light; anchors.verticalCenter: parent.verticalCenter }
            }
            WLbl { b: root; text: root.desc; color: root.accent; font.pixelSize: root.fz(16); font.weight: Font.Medium }
        }
    }
}
