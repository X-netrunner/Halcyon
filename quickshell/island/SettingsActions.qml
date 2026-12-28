// What the Settings window's buttons do (Settings.qml `action(id)`). One id in, one thing done.
import QtQuick
import Quickshell

Scope {
    id: actions

    property var shell: null             // shell.qml's root
    property var prefs: null
    property var wallLayer: null
    property var term: null
    property var splash: null
    property var skyView: null
    property var versions: null
    property var security: null
    property var bindsTimer: null
    property var reloadAll: null
    property var hyTimer: null
    property var specsTimer: null
    property var gcTimer: null

    function run(id) {
        if (id === "wallpaper") shell.randomWallpaper()
        else if (id === "wallpaper-back") wallLayer.back()
        else if (id === "wallpaper-keep") wallLayer.keep()
        else if (id === "config") shell.editConfig()
        else if (id === "cheatsheet") shell.runCommand("cheatsheet")
        else if (id === "reload") reloadAll.running = true
        else if (id === "hypr-reload") bindsTimer.restart()        // Settings > Touchpad gestures / Mouse buttons: Hyprland reads the new choices (batched like the shortcuts)
        else if (id === "nightlight") Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Halcyon/scripts/toggle_nightlight.sh"])
        else if (id === "touchpad") Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Halcyon/scripts/toggle_touchpad.sh"])
        else if (id === "gestures") Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Halcyon/scripts/toggle_gestures.sh"])
        else if (id === "wifi-powersave") Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Halcyon/scripts/toggle_wifi_powersave.sh"])
        else if (id === "termcolors") Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Halcyon/scripts/term-colors.sh", "--now"])
        else if (id === "layout") { Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Halcyon/scripts/toggle_layout.sh"]); hyTimer.restart() }
        else if (id === "reset-look") shell.resetLook()
        else if (id === "startup-view") prefs.openStartup()
        else if (id === "splash-preview") splash.play()
        else if (id === "login-apply") { var gs = Quickshell.env("HOME") + "/.config/Halcyon/scripts"; Quickshell.execDetached(["bash", gs + "/apps.sh", "term-exec", "bash", "-c", "bash \"$1/halcyon-greeter.sh\" apply; echo; read -n1 -r -p 'Press any key to close '", "x", gs]) }
        else if (id.indexOf("login-mgr:") === 0) {                   // Settings > Login screen > Installed login managers: sudo in a console
            var dm = id.substring(10)
            if (/^[A-Za-z0-9._-]+$/.test(dm)) {
                var lgs = Quickshell.env("HOME") + "/.config/Halcyon/scripts"
                Quickshell.execDetached(["bash", lgs + "/apps.sh", "term-exec", "bash", "-c", "bash \"$1/login-manager-select.sh\" use \"$2\"; echo; read -n1 -r -p 'Press any key to close '", "x", lgs, dm])
            }
        }
        else if (id === "rice-add") prefs.openRice("add", "")                     // Settings > System > Switch rice: windows inside Halcyon (a file chooser or terminal would open under Settings)
        else if (id === "rice-back") prefs.openRice("back", "")
        else if (id.indexOf("rice-use:") === 0) {
            var rid = id.substring(9)
            if (/^[A-Za-z0-9._-]+$/.test(rid)) prefs.openRice("use", rid)
        }
        else if (id === "greeter-preview") Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-greeter.sh", "preview"])
        else if (id === "splash-unlock-preview") splash.playMode("unlock")
        else if (id === "splash-shutdown-preview") splash.playMode("shutdown")
        else if (id === "plymouth-install" || id === "plymouth-remove") { var pm = Quickshell.env("HOME") + "/.config/Halcyon/scripts"; Quickshell.execDetached(["bash", pm + "/apps.sh", "term-exec", "bash", "-c", "bash \"$1/halcyon-plymouth.sh\" $2; echo; read -n1 -r -p 'Press any key to close '", "x", pm, id === "plymouth-install" ? "install" : "remove"]) }
        else if (id === "sky-open") skyView.show()
        else if (id === "splash-sound-preview") Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Halcyon/scripts/splash-sound.sh", "login"])
        else if (id === "pm-reset") { Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Halcyon/scripts/power-conf.sh", "reset"]); prefs.pmReload() }
        else if (id.indexOf("cmd:") === 0) { prefs.hide(); shell.runCommand(id.substring(4)) }
        else if (id === "tour-replay") { prefs.hide(); shell.tourReplay() }
        else if (id === "greeting-paste") Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Halcyon/scripts/greeting-conf.sh", "paste"])
        else if (id === "greeting-edit") Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Halcyon/scripts/greeting-conf.sh", "edit"])
        else if (id === "greeting-preview") term.run("bash " + Quickshell.env("HOME") + "/.config/Halcyon/scripts/greeting-conf.sh preview")
        else if (id === "rec-open") Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Halcyon/scripts/screen-record.sh", "open"])
        else if (id === "rec-last") Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Halcyon/scripts/screen-record.sh", "last"])
        else if (id === "rec-toggle") shell.toggleRecording()
        else if (id === "mem-report") term.run("bash " + Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-mem.sh")
        else if (id === "dbg-doctor" || id === "dbg-doctor-fix") { prefs.hide(); term.run("bash " + Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-doctor.sh" + (id === "dbg-doctor-fix" ? " --fix" : "")) }
        else if (id === "dbg-selftest" || id === "dbg-selftest-quick") { prefs.hide(); term.run("bash " + Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-selftest.sh" + (id === "dbg-selftest-quick" ? " --quick" : "")) }
        else if (id === "dbg-memwhere") term.run("bash " + Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-mem-where.sh")
        else if (id === "dbg-log") { prefs.hide(); term.run("bash -c \"(qs log 2>/dev/null || quickshell log 2>/dev/null) | tail -n 300; echo; read -n1 -r -p 'Press any key to close'\"") }
        else if (id === "restore-device" || id === "restore-home") { var rh = Quickshell.env("HOME") + "/.config/Halcyon/scripts"; Quickshell.execDetached(["bash", rh + "/apps.sh", "term-exec", "bash", "-c", "bash \"$1\" $2; echo; read -n1 -r -p 'Press any key to close '", "x", rh + "/restore-device.sh", id === "restore-home" ? "--home" : ""]) }
        else if (id === "backup-device" || id === "backup-home") { var bh = Quickshell.env("HOME") + "/.config/Halcyon/scripts"; Quickshell.execDetached(["bash", bh + "/apps.sh", "term-exec", "bash", "-c", "bash \"$1\" $2; echo; read -n1 -r -p 'Press any key to close '", "x", bh + "/backup-device.sh", id === "backup-home" ? "--home" : ""]) }
        else if (id === "safety-check") { var sc = Quickshell.env("HOME") + "/.config/Halcyon/scripts"; Quickshell.execDetached(["bash", sc + "/apps.sh", "term-exec", "bash", "-c", "if [ -x /usr/local/bin/safety-check ]; then sudo /usr/local/bin/safety-check && bash \"$1/remind.sh\" done safety; else echo 'The safety check is not installed: ./install.sh --safety-check'; fi; echo; read -n1 -r -p 'Press any key to close '", "x", sc]) }
        else if (id === "versions-open") { prefs.hide(); versions.show() }
        else if (id === "security-overview" || id === "security-firewall" || id === "security-antivirus" || id === "security-exceptions") { prefs.hide(); security.show(id.substring(9)) }
        else if (id.indexOf("firewall-select:") === 0) {            // Settings > Security > Firewall: on | off, with sudo in the console
            var fwm = id.substring(16)
            if (fwm === "on" || fwm === "off") { prefs.hide(); term.run("bash " + Quickshell.env("HOME") + "/.config/Halcyon/scripts/firewall-select.sh " + fwm) }
        }
        else if (id.indexOf("antivirus-select:") === 0) {          // Settings > Security > Antivirus: ai | clamav | off, with sudo in the console
            var avm = id.substring(17)
            if (avm === "ai" || avm === "clamav" || avm === "off") { prefs.hide(); term.run("bash " + Quickshell.env("HOME") + "/.config/Halcyon/scripts/antivirus-select.sh " + avm) }
        }
        else if (id === "fw-center") { prefs.hide(); shell.runCommand("firewall") }            // Settings > Security > ai-firewall: these five had no handler, so the buttons did nothing
        else if (id === "fw-page") { prefs.hide(); shell.runCommand("firewall-page") }
        else if (id === "fw-top") shell.runCommand("firewall-dashboard")
        else if (id === "fw-doctor") { prefs.hide(); term.run("sudo ai-firewall doctor --fix") }
        else if (id === "fw-config") { prefs.hide(); term.run("sudo -e /etc/ai-firewall/config.toml") }
        else if (id.indexOf("antivirus-ai:") === 0) {                // Settings > Security > AI review of alerts: on | off, with sudo in the console
            var avi = id.substring(13)
            if (avi === "on" || avi === "off") { prefs.hide(); term.run("bash " + Quickshell.env("HOME") + "/.config/Halcyon/scripts/antivirus-ai.sh " + avi) }
        }
        else if (id === "fx-safe-on") shell.fxRun(["safe-mode", "on"])
        else if (id === "fx-safe-off") shell.fxRun(["safe-mode", "back"])
        else if (id === "adapt-reset") Quickshell.execDetached([Quickshell.env("HOME") + "/.config/Halcyon/bin/hx", "adapt-reset"])
        else if (id === "netlearn-reset") Quickshell.execDetached(["rm", "-f", Quickshell.env("HOME") + "/.local/state/island/adaptive-net.tsv"])
        else if (id === "detect-ram") { Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Halcyon/scripts/refresh-ram.sh", "--gui"]); specsTimer.restart() }
        else if (id === "opt-sweet-spot") {
            shell.applyResMode("medium")
            shell.setHy("blurPasses", 2)
            shell.setHy("blurSize", 5)
            shell.setSetting("opt:starsBar", false)
            shell.setSetting("opt:fps", 60)
            shell.setSetting("opt:lazyLoad", true)
            gcTimer.restart()
        }
        else if (id === "opt-trim-mem") {
            gc()
            gcTimer.restart()
        }
        else if (id === "opt-adaptive-advisor") term.run("python3 " + Quickshell.env("HOME") + "/.config/Halcyon/scripts/adaptive-advisor.py")
        else if (id === "opt-llm-advisor") term.run("python3 " + Quickshell.env("HOME") + "/.config/Halcyon/scripts/adaptive-advisor.py --llm")
        else if (id === "login-status") term.run("bash " + Quickshell.env("HOME") + "/.config/Halcyon/scripts/login-status.sh status")
        else if (id === "login-enable-lock") Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Halcyon/scripts/login-status.sh", "enable-lock"])
        else if (id === "login-remove-lock") Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Halcyon/scripts/login-status.sh", "remove-lock"])
    }
}
