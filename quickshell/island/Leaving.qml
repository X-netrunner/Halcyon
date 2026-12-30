import QtQuick

// A row that is being deleted closes up first: run(key, fn) holds `key` for a moment (the row with it shrinks), then calls fn.
// The delegate binds its size to `key !== its own`. With reduced motion fn runs at once. A second delete finishes the first.
QtObject {
    id: l
    property var pal
    property int ms: 170
    property var key: null
    property var job: null
    function run(k, fn) {
        finish()
        key = k; job = fn
        if (pal && pal.motion > 0.05) wait.restart(); else finish()
    }
    function finish() {
        var f = job
        if (!f) return
        wait.stop()
        job = null
        f()                 // the row leaves the model first ...
        key = null          // ... so it never springs open again
    }
    property Timer wait: Timer { interval: l.ms; onTriggered: l.finish() }
    Component.onDestruction: finish()
}
