// The tour (Tour.qml) plus its challenges ("try" in features.json): the step waits until you open the thing yourself, then you get
// a star. While it waits nothing is opened for you (and nothing you opened is closed again); "Show me" opens it like a normal step.
import QtQuick

Tour {
    id: guide

    property var isOpen: null            // function(name): has the user opened that thing?
    property bool holding: false         // waiting for them to open it
    signal demo(string name)             // show this step's demo ("" = put it away)

    function showDemo() {
        holding = false
        var name = step ? (step.demo || "") : ""
        demo(name)
        raiseLater.restart()         // whatever opened (the launcher above all) took the keyboard: Enter must stay "next", not "launch"
    }
    onStepShown: step => {
        if (step.try && !isDone(step.id)) {
            holding = true
            demo("")                 // the last step's demo goes away; this one waits for you
            return
        }
        holding = false
        var name = step.demo || ""
        demo(name)
        if (name !== "") raiseLater.restart()        // the tour keeps the keyboard (the launcher would take Enter)
    }
    onShowMe: showDemo()
    onFinished: completed => { holding = false; demo("") }

    Timer {
        interval: 150; repeat: true; running: guide.open && guide.holding
        onTriggered: {
            if (!guide.step || !guide.step.try) { guide.holding = false; return }
            if (guide.isOpen(guide.step.try.check)) { guide.challengeDone(); guide.showDemo() }
        }
    }
    // windows that open on top of the tour's own window: put it back on top after they have appeared
    Timer { id: raiseLater; interval: 220; onTriggered: if (guide.open) guide.raise() }
}
