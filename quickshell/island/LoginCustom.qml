import QtQuick

// CUSTOM: every piece of the login screen is its own movable element (LoginElement.qml): clock, date, picture, name, password box, status line, session,
// power words, Wi-Fi, battery, keyboard layout. Where each sits, its size, font, colour, opacity and capitals come from host.custom (the Login builder's
// Elements section edits it, LoginCustom.js checks it). Enter, Tab, arrows, the lists and the shake work exactly as in the other layouts.
Item {
    id: lay
    property var host
    readonly property var pal: host.pal
    readonly property real u: Math.max(0.4, height / 1080)
    function focusInput() { fieldBox.focusInput() }
    function fam(f) { return f === "serif" ? pal.serifFont : (f === "mono" ? pal.mono : pal.uiFont) }
    function col(k) { return k === "accent" ? pal.accent : (k === "muted" ? pal.muted : pal.text) }

    LoginElement {
        id: clockEl; host: lay.host; eid: "clock"
        Text {
            text: host.timeText + (host.ampm !== "" ? " " + host.ampm.toLowerCase() : "")
            color: lay.col(clockEl.c.col)
            font.family: lay.fam(clockEl.c.font); font.italic: clockEl.c.it
            font.pixelSize: Math.round(140 * lay.u * clockEl.c.s)
        }
    }
    LoginElement {
        id: dateEl; host: lay.host; eid: "date"
        Text {
            text: host.dateText
            color: lay.col(dateEl.c.col)
            font.family: lay.fam(dateEl.c.font)
            font.pixelSize: Math.round(17 * lay.u * dateEl.c.s)
            font.capitalization: dateEl.c.up ? Font.AllUppercase : Font.MixedCase
            font.letterSpacing: dateEl.c.up ? 2.5 : 0
        }
    }
    LoginElement {
        id: avatarEl; host: lay.host; eid: "avatar"
        LoginAvatar {
            host: lay.host; turn: true
            size: Math.round(96 * lay.u * avatarEl.c.s)
            src: host.avatar; initial: (host.userLabel || "?").charAt(0).toUpperCase()
        }
    }
    LoginElement {
        id: nameEl; host: lay.host; eid: "name"
        Text {
            text: host.userLabel + (host.canSwitchMenu ? "  ▾" : "")
            color: nameMa.containsMouse ? lay.pal.text : lay.col(nameEl.c.col)
            opacity: 1 - 0.8 * host.spin
            transform: Translate { x: host.spinDir * 30 * host.spin }
            font.family: lay.fam(nameEl.c.font)
            font.pixelSize: Math.round(20 * lay.u * nameEl.c.s)
            font.capitalization: nameEl.c.up ? Font.AllUppercase : Font.MixedCase
            font.letterSpacing: nameEl.c.up ? 2.5 : 0
            MouseArea { id: nameMa; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: host.interactive && !host.editing && host.canSwitchMenu; onClicked: host.menuToggle("user") }
        }
    }
    LoginElement {
        id: fieldEl; host: lay.host; eid: "field"
        LoginField {
            id: fieldBox
            host: lay.host
            variant: fieldEl.c.v
            width: Math.round(330 * lay.u * fieldEl.c.s)
            height: Math.max(36, Math.round(46 * Math.min(1.5, lay.u * Math.max(0.8, fieldEl.c.s))))
        }
    }
    LoginElement {
        id: statusEl; host: lay.host; eid: "status"
        Text {
            width: Math.round(440 * lay.u * statusEl.c.s)
            horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
            text: host.line !== "" ? host.line : (host.editing ? "status line" : " ")
            color: host.line !== "" ? host.lineColor : Qt.alpha(lay.pal.muted, 0.6)
            font.family: lay.fam(statusEl.c.font)
            font.pixelSize: Math.round(14 * lay.u * statusEl.c.s)
        }
    }
    LoginElement {
        id: sessionEl; host: lay.host; eid: "session"; avail: host.sessionName !== ""
        Text {
            text: host.sessionName + (host.sessionCount > 1 ? "  ▾" : "")
            color: sMa.containsMouse ? lay.pal.text : lay.col(sessionEl.c.col)
            opacity: 1 - 0.8 * host.sspin
            font.family: lay.fam(sessionEl.c.font)
            font.pixelSize: Math.round(14 * lay.u * sessionEl.c.s)
            font.capitalization: sessionEl.c.up ? Font.AllUppercase : Font.MixedCase
            font.letterSpacing: sessionEl.c.up ? 1.5 : 0
            MouseArea { id: sMa; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: host.interactive && !host.editing && host.sessionCount > 1; onClicked: host.menuToggle("session") }
        }
    }
    LoginElement {
        id: powerEl; host: lay.host; eid: "power"; avail: host.canPower
        LoginWords {
            host: lay.host
            pixelSize: Math.round(14 * lay.u * powerEl.c.s)
            family: lay.fam(powerEl.c.font)
            upper: powerEl.c.up
            spacing: Math.round(24 * lay.u * powerEl.c.s)
        }
    }
    LoginElement {
        id: wifiEl; host: lay.host; eid: "wifi"; avail: host.wifiName !== ""
        Text { text: host.wifiName; color: lay.col(wifiEl.c.col); font.family: lay.fam(wifiEl.c.font); font.pixelSize: Math.round(13 * lay.u * wifiEl.c.s) }
    }
    LoginElement {
        id: batEl; host: lay.host; eid: "battery"; avail: host.batText !== ""
        Text { text: host.batText; color: host.batLow ? lay.pal.bad : lay.col(batEl.c.col); font.family: lay.fam(batEl.c.font); font.pixelSize: Math.round(13 * lay.u * batEl.c.s) }
    }
    LoginElement {
        id: kbEl; host: lay.host; eid: "keyboard"; avail: host.kbText !== ""
        Text { text: host.kbText; color: lay.col(kbEl.c.col); font.family: lay.fam(kbEl.c.font); font.pixelSize: Math.round(13 * lay.u * kbEl.c.s) }
    }

    // the two lists open beside the piece that asked for them
    LoginMenu {
        host: lay.host; kind: "user"
        x: Math.max(8, Math.min(lay.width - width - 8, nameEl.x + nameEl.width / 2 - width / 2))
        y: nameEl.y + nameEl.height + 10 + height > lay.height ? Math.max(8, nameEl.y - height - 10) : nameEl.y + nameEl.height + 10
    }
    LoginMenu {
        host: lay.host; kind: "session"
        x: Math.max(8, Math.min(lay.width - width - 8, sessionEl.x))
        y: sessionEl.y + sessionEl.height + 10 + height > lay.height ? Math.max(8, sessionEl.y - height - 10) : sessionEl.y + sessionEl.height + 10
    }
}
