// Alive wallpaper, the logic only (no picture, no UI): runs scripts/alive.py and keeps what it says.
// Off (opt.deskAlive !== true): no process and no timer runs. AliveCard.qml is the UI, Wallpaper.qml draws the result.
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false
    property var opt: ({})
    property string picture: ""          // the wallpaper asked for last
    property bool usable: true           // false: live wallpaper / picture switched off

    readonly property bool enabled_: !!opt && opt.deskAlive === true
    readonly property string levelOpt: (opt && opt.deskAliveLevel) || "auto"
    readonly property string script: Quickshell.env("HOME") + "/.config/Halcyon/scripts/alive.py"

    property string phase: "off"         // off | checking | ask | busy | ready | error | skipped | cancelled
    property string stage: ""
    property string message: ""
    property real done: 0
    property real total: 0
    property string unit: ""
    property var plan: null
    property string depthPath: ""
    property string forPicture: ""       // the picture depthPath belongs to
    property real cacheBytes: 0
    property real modelBytes: 0
    property var quality: null          // recommended level and time per level, from alive.py
    readonly property int qualityOpt: (opt && Number(opt.deskAliveQuality)) || 0
    onQualityOptChanged: if (enabled_) { drop(); debounce.restart() }

    readonly property bool motionOn: !!opt && opt.deskAliveMotion === true || !!opt && opt.deskAliveAuto === true
    property string motionPath: ""       // movement mask, its preview and the types in it
    property string previewPath: ""
    property var types: []
    property var auto: null               // settings suggested for this picture
    property string subjectPath: ""      // where the people are
    property string motionFor: ""
    property real motionBytes: 0         // size of the extra download
    property bool forced: false          // Redo also looks for movement again

    readonly property bool blinkOn: !!opt && opt.deskAliveBlink === true
    property string lidsPath: ""         // closed lids, who can blink, and which picture they belong to
    property var people: []
    property string eyesKey: ""
    property string blinkFor: ""
    property string blinkNote: ""

    property var next: null              // job waiting for the running one to end
    property var last: null              // for Retry

    readonly property string want: (enabled_ ? "on" : "off") + "|" + usable + "|" + picture + "|" + motionOn + "|" + blinkOn
    onWantChanged: debounce.restart()
    Component.onCompleted: if (enabled_) debounce.restart()
    Timer { id: debounce; interval: 350; onTriggered: root.update() }

    function update() {
        if (job.running && (job.kind === "clear-cache" || job.kind === "remove-models")) return   // let a clean-up finish
        if (!enabled_) { drop(); phase = "off"; return }
        if (job.running && job.kind === "setup") return                    // a download is not thrown away by a new wallpaper
        if (!usable || picture === "") { drop(); phase = "skipped"; message = "Waiting for a still wallpaper"; return }
        if (depthPath !== "" && forPicture === picture) {
            var more = followUp(picture, false)
            if (more && !(job.running && job.kind === more[0])) start(more)
            return
        }
        start(["run", picture])
    }
    function drop() {
        next = null; depthPath = ""; forPicture = ""; clearMotion(); clearBlink()
        if (job.running) { job.stale = true; job.running = false }
    }
    // movement first, then eyes: one job at a time
    function followUp(pic, force) {
        var args = motionOn && motionFor !== pic ? ["detect", pic] : blinkOn && blinkFor !== pic ? ["blink", pic] : null
        if (args && force) args.push("--force")
        return args
    }
    function clearBlink() { lidsPath = ""; people = []; eyesKey = ""; blinkFor = ""; blinkNote = "" }
    function clearMotion() { motionPath = ""; previewPath = ""; types = []; motionFor = ""; auto = null; subjectPath = "" }
    function start(args) {
        last = args
        if (args[0] === "run") { depthPath = ""; forPicture = ""; forced = args.indexOf("--force") >= 0; clearMotion(); clearBlink() }
        if (args[0] === "detect") clearMotion()
        if (args[0] === "blink") clearBlink()
        if (job.running) { next = args; job.stale = true; job.running = false; return }
        var looking = args[0] === "run" || args[0] === "detect" || args[0] === "blink"
        phase = looking ? "checking" : "busy"
        stage = looking ? "Checking" : args[0] === "setup" ? "Starting" : "Removing"
        message = ""; done = 0; total = 0
        job.kind = args[0]; job.pic = looking ? args[1] : ""; job.stale = false
        job.command = ["python3", script].concat(args, ["--level", levelOpt, "--quality", String(qualityOpt)])
        job.running = true
    }
    function install() { start(["setup"]) }
    function installMotion() { start(["setup", "--motion"]) }
    function cancel() {
        if (job.running && (job.kind === "detect" || job.kind === "blink")) {                        // the depth picture stays
            next = null; job.stale = true; job.running = false; phase = "ready"; message = "Cancelled"
            return
        }
        drop(); phase = "cancelled"; message = "Cancelled"
    }
    function retry() { if (last && (last[0] === "setup" || last[0] === "detect" || last[0] === "blink")) start(last); else redo() }
    function redo() { if (picture !== "") start(["run", picture, "--force"]) }
    function clearCache() { start(["clear-cache"]) }
    function removeModels() { start(["remove-models"]) }
    function refreshInfo() { if (!infoProc.running) infoProc.running = true }

    function read(line) {
        var m
        try { m = JSON.parse(line) } catch (e) { return }
        if (m.stage === "need_setup") { plan = m.plan; phase = "ask" }
        else if (m.stage === "error") { phase = "error"; message = m.message }
        else if (m.stage === "need_motion") { motionBytes = m.download; phase = "askmotion" }
        else if (m.stage === "skipped") {
            if (m.task === "blink") { blinkFor = job.pic; blinkNote = m.message; phase = "ready" }      // depth and movement stay
            else { phase = "skipped"; message = m.message }
        }
        else if (m.stage === "info") {
            cacheBytes = m.cache; modelBytes = m.models
            if (m.quality) quality = m.quality
            if (job.running && (job.kind === "clear-cache" || job.kind === "remove-models")) phase = "removed"
        }
        else if (m.stage === "done") {
            if (m.task === "setup") {
                if (usable && picture !== "") next = ["run", picture]
                else { phase = "skipped"; message = "Set up. Waiting for a still wallpaper" }
            }
            else if (m.task === "detect") {
                motionFor = job.pic; motionPath = m.path; previewPath = m.preview; types = m.types; auto = m.auto || null; subjectPath = m.subject || ""; phase = "ready"; message = m.message; refreshInfo()
                next = followUp(job.pic, forced)
            }
            else if (m.task === "blink") { blinkFor = job.pic; lidsPath = m.path; people = m.people; eyesKey = m.key; phase = "ready"; message = m.message; refreshInfo() }
            else {
                forPicture = job.pic; depthPath = m.path; phase = "ready"; message = m.message; refreshInfo()
                next = followUp(job.pic, forced)
            }
        } else { phase = "busy"; stage = m.stage; message = m.message; done = m.done; total = m.total; unit = m.unit || "" }
    }

    Process {
        id: job
        property string kind: ""
        property string pic: ""
        property bool stale: false       // cancelled: ignore what it still prints
        stdout: SplitParser { onRead: data => { if (!job.stale) root.read(data) } }
        onExited: code => {
            var n = root.next
            root.next = null
            if (n) { root.start(n); return }
            if (stale) return
            if (root.phase === "removed") { root.phase = "cancelled"; root.message = "Removed"; if (kind === "clear-cache") root.update() }
            else if (root.phase === "busy" || root.phase === "checking") { root.phase = "error"; root.message = "The worker stopped (code " + code + "). Press Retry." }
        }
    }
    Process {
        id: infoProc
        command: ["python3", root.script, "info", "--level", root.levelOpt]
        stdout: SplitParser { onRead: data => { try { var m = JSON.parse(data); root.cacheBytes = m.cache; root.modelBytes = m.models; if (m.quality) root.quality = m.quality } catch (e) {} } }
    }
}
