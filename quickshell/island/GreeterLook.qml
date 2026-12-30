// ---- the login screen (greetd greeter, greeter/shell.qml) is the lock screen's twin. Everything it needs to look exactly the same
// (palette, fonts, sizes, the picture constellation, flying stars, sysmode art, the lock screen's background settings) is written
// to ~/.cache/island/greeter-look.json a moment after anything changes; scripts/halcyon-greeter.sh sync copies it to the greeter.
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: writer

    property var shell: null             // shell.qml's root
    property var pal: null
    property var lock: null              // the lock screen

    function lookJson() {
        var c = function (x) { return String(x) }
        return JSON.stringify({
            v: 1, zen: pal.zen, calm: pal.calm, solid: pal.solid, light: pal.light, uiFont: pal.uiFont, serifFont: pal.serifFont, monoFont: pal.mono, clock24: shell.clock24,
            tCap: pal.tCap, tBody: pal.tBody, tTitle: pal.tTitle, tDisplay: pal.tDisplay,
            bg: c(pal.bg), surface: c(pal.surface), accent: c(pal.accent), accent2: c(pal.accent2), text: c(pal.text), muted: c(pal.muted), bad: c(pal.bad),
            boxFill: c(pal.box(Qt.alpha(pal.surface, 0.85))), line: c(pal.line), lineFocus: c(pal.lineFocus),
            motion: pal.motion, decor: pal.decor, starSlow: pal.starSlow, growthOn: pal.growthOn, growth: pal.growth,
            artQuality: pal.artQuality, artFps: pal.artFps, gpuLines: pal.gpuLines,
            stars: lock.stars, ringFill: c(pal.box(Qt.alpha(pal.surface, 0.9))),
            flyCount: shell.boxStarCount, flyLoop: shell.boxStarLoop,
            sysmode: shell.sysmode, profileStars: shell.profileStars, starData: shell.starData,
            name: lock.name, user: Quickshell.env("USER"), avatar: shell.avatarPath,
            bgMode: lock.bgMode, blur: lock.blurRadius, tint: lock.tint
        })
    }
    Process {
        id: lookProc
        stdinEnabled: true
        command: ["sh", "-c", "d=\"$HOME/.cache/island\"; mkdir -p \"$d\"; head -n 1 > \"$d/greeter-look.json.tmp\" && mv -f \"$d/greeter-look.json.tmp\" \"$d/greeter-look.json\""]
    }
    Timer {
        id: lookT
        interval: 3000
        onTriggered: { if (!shell.settingsLoaded || lookProc.running) return; lookProc.running = true; lookProc.write(writer.lookJson() + "\n") }
    }
    // (in a Connections block: shell.qml already has its own onProfileNameChanged / onSettingsLoadedChanged further up, and a second
    // handler of the same name on the same object stops the whole island from loading: "Property value set multiple times")
    Connections {
        target: writer.shell
        function onOptChanged() { lookT.restart() }
        function onStarDataChanged() { lookT.restart() }
        function onSysmodeChanged() { lookT.restart() }
        function onProfileNameChanged() { lookT.restart() }
        function onAvatarPathChanged() { lookT.restart() }
        function onSettingsLoadedChanged() { if (shell.settingsLoaded) lookT.restart() }
    }
    Connections { target: pal; function onAccentChanged() { lookT.restart() } function onBgChanged() { lookT.restart() } function onUiFontChanged() { lookT.restart() } }
}
