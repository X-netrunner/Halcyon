import QtQuick

// One undoable action: the caller hides the thing at once, `commit` runs after 5 s unless undo() comes first.
QtObject {
    id: p
    property var job: null                  // { key, label, commit, undo }
    readonly property bool active: job !== null
    readonly property var key: job ? job.key : null
    function ask(key, label, commit, undo) { flush(); job = { key: key, label: label, commit: commit, undo: undo }; wait.restart() }
    function flush() { var j = job; if (!j) return; wait.stop(); job = null; j.commit() }
    function undo() { var j = job; if (!j) return; wait.stop(); job = null; j.undo() }
    property Timer wait: Timer { interval: 5000; onTriggered: p.flush() }
    Component.onDestruction: flush()
}
