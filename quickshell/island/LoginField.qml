import QtQuick

// The password box of the new login layouts, the same behaviour as the classic pill: dots that pop in, a ring on every key press, a shake on a
// wrong password, a breathing ring while the fingerprint reader listens, "show / hide". variant "pill" (a rounded box) or "line" (only an underline).
// Keys go to host.keyed() (the host decides what Tab, Left, Esc ... do); Enter is host.submit(); typing is host.typed().
Item {
    id: f
    property var host
    property string variant: "pill"
    property string placeholder: "Password"
    property int fontSize: 0
    property string family: ""
    readonly property bool focused: input.activeFocus
    readonly property var pal: host.pal
    function focusInput() { if (host.interactive) input.forceActiveFocus() }
    height: 46

    // the shape
    Rectangle {
        id: box
        visible: f.variant === "pill"
        anchors.fill: parent
        radius: height / 2
        color: host.boxFill
        border.width: 1
        border.color: host.statusKind === "bad" ? f.pal.bad : (f.focused ? f.pal.lineFocus : f.pal.line)
        Behavior on border.color { ColorAnimation { duration: f.pal.dFast } }
    }
    Rectangle {
        id: under
        visible: f.variant === "line"
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        height: f.focused ? 2 : 1
        color: host.statusKind === "bad" ? f.pal.bad : (f.focused ? f.pal.accent : f.pal.muted)
        opacity: f.focused ? 0.9 : 0.5
    }
    // the fingerprint reader is listening: a soft ring (pill) or a brighter line breathes
    Rectangle {
        anchors.fill: parent; anchors.margins: -6; radius: height / 2
        color: "transparent"
        border.width: 1.5; border.color: f.pal.accent
        visible: f.variant === "pill" && host.scanning && !host.busy && host.statusKind !== "bad"
        opacity: 0.2
        SequentialAnimation on opacity {
            loops: Animation.Infinite
            running: host.scanning && !host.busy && f.pal.motion > 0.05 && host.interactive
            NumberAnimation { to: 0.75; duration: 1000; easing.type: Easing.InOutSine }
            NumberAnimation { to: 0.2; duration: 1000; easing.type: Easing.InOutSine }
        }
    }
    // a soft pulse leaves the box on every key press (TypePulse.qml: the same number of pixels on every side, so it keeps the box's own round shape)
    TypePulse {
        id: pulse
        anchors.fill: parent
        tone: host.statusKind === "bad" ? f.pal.bad : (host.pulseColor === "text" ? f.pal.text : f.pal.accent)
        style: host.pulseStyle !== undefined ? host.pulseStyle : "soft"
        strength: host.pulseStrength !== undefined ? host.pulseStrength : 1
        reach: host.pulseReach !== undefined ? host.pulseReach : 1
        speed: host.pulseSpeed !== undefined ? host.pulseSpeed : 1
        underline: f.variant === "line"
        corner: -1
    }
    Connections { target: host; function onKickTickChanged() { if (host.interactive || host.pulseDemo === true) pulse.fire() } }

    // wrong password: the whole box shakes
    transform: Translate { id: shk; x: 0 }
    SequentialAnimation {
        id: shake
        NumberAnimation { target: shk; property: "x"; to: -14; duration: 50 }
        NumberAnimation { target: shk; property: "x"; to: 14; duration: 90 }
        NumberAnimation { target: shk; property: "x"; to: -8; duration: 80 }
        NumberAnimation { target: shk; property: "x"; to: 0; duration: 60 }
    }
    Connections { target: host; function onShakeTickChanged() { if (host.interactive) shake.restart() } }

    // the password as dots; they ripple while PAM checks
    property real wave: 0
    NumberAnimation on wave { from: 0; to: 6.2832; duration: 900; loops: Animation.Infinite; running: f.visible && host.busy && host.interactive && f.pal.motion > 0.3 }
    Row {
        anchors.centerIn: parent
        spacing: 8
        visible: !host.reveal
        Repeater {
            model: Math.min(host.buffer.length, 14)
            delegate: Rectangle {
                required property int index
                width: 9; height: 9; radius: 4.5
                color: host.statusKind === "bad" ? f.pal.bad : f.pal.text
                border.width: 1; border.color: Qt.alpha(f.pal.bg, 0.55)          // a thin edge, so a dot stays visible on a wallpaper of its own colour
                NumberAnimation on scale { from: 0.2; to: 1; duration: 240; easing.type: Easing.OutBack; easing.overshoot: 2.4 }
                NumberAnimation on opacity { from: 0; to: 1; duration: 150 }
                transform: Translate { y: host.busy ? -4 * Math.sin(f.wave - index * 0.7) : 0 }
            }
        }
    }
    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: 24; anchors.rightMargin: 24
        verticalAlignment: TextInput.AlignVCenter
        horizontalAlignment: TextInput.AlignHCenter
        echoMode: TextInput.Password
        passwordCharacter: "•"
        color: "transparent"
        selectionColor: "transparent"
        selectedTextColor: "transparent"
        cursorVisible: false
        cursorDelegate: Item {}
        font.family: f.family !== "" ? f.family : f.pal.uiFont
        font.pixelSize: f.pal.tTitle + 2
        enabled: host.interactive && !host.busy && !host.leaving
        focus: host.interactive
        maximumLength: 256
        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
        text: host.buffer
        onTextEdited: host.typed(text)
        onAccepted: host.submit()
        Connections { target: host; function onBufferChanged() { if (input.text !== host.buffer) input.text = host.buffer } }
        Keys.onPressed: event => host.keyed(event)
        // the window only gets focus once the compositor maps it: keep trying until the box has it (no timer once it has)
        Timer { interval: 80; repeat: true; running: host.interactive && !input.activeFocus && !host.leaving; onTriggered: input.forceActiveFocus() }
        Component.onCompleted: if (host.interactive) forceActiveFocus()
    }
    Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; 
        anchors.centerIn: parent
        width: parent.width - 110
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideLeft
        visible: host.reveal && host.buffer.length > 0
        text: host.buffer
        color: host.statusKind === "bad" ? f.pal.bad : f.pal.text
        font.family: f.family !== "" ? f.family : f.pal.uiFont
        font.pixelSize: f.pal.tTitle
    }
    Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; 
        visible: host.canReveal && host.buffer.length > 0 && !host.busy
        anchors.right: parent.right; anchors.rightMargin: f.variant === "pill" ? 20 : 2; anchors.verticalCenter: parent.verticalCenter
        text: host.reveal ? "hide" : "show"
        color: eyeMa.containsMouse ? f.pal.text : f.pal.muted
        font.family: f.pal.uiFont; font.pixelSize: f.pal.tCap
        transform: PressShrink { pal: f.pal; area: eyeMa }
        Behavior on color { ColorAnimation { duration: f.pal.dFast } }
        MouseArea { id: eyeMa; anchors.fill: parent; anchors.margins: -8; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: host.revealToggle() }
    }
    Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; 
        anchors.centerIn: parent
        visible: host.buffer === "" && !host.busy
        text: f.placeholder
        color: f.pal.textFaint
        font.family: f.family !== "" ? f.family : f.pal.uiFont
        font.pixelSize: f.fontSize > 0 ? f.fontSize : f.pal.tBody + 1
    }
}
