import QtQuick

// The Calendar tab of the rail dashboard: the tab the box opens on (Dashboard.qml). Two calm columns with room round everything, no boxes:
//   left   the month: its name and two quiet arrows, the days (a dot per event, the accent disc is today, a ring is the chosen day)
//   right  the chosen day: a big date, what is on it (the same events CalPage.qml lists), the next task and "Open calendar" at the foot;
//          with no calendar connected yet, a short note and a Connect button that opens the full calendar's connect page
// Everything comes from the Calendar scope (Calendar.qml, shell.qml's `calendar`): nothing is read or invented here.
Item {
    id: root
    property var pal
    property var cal: null
    property bool active: false              // the tab is on screen
    signal openFull()

    implicitWidth: 704
    implicitHeight: 292

    readonly property bool ok: cal !== null && cal !== undefined
    readonly property bool linked: ok && cal.cfg && cal.cfg.configured === true
    readonly property date nowD: new Date(ok ? cal.now : Date.now())
    readonly property var months: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    readonly property var days: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
    readonly property int cellW: 44
    readonly property int cellH: 35
    readonly property int leftW: cellW * 7
    readonly property int gutter: 56
    readonly property var soft: [0.34, 0.8, 0.34, 1, 1, 1]

    // ------------------------------------------------------------ left: the month
    Item {
        id: monthCol
        x: 0; y: 0
        width: root.leftW
        height: root.height

        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            id: monthTitle
            x: 6; y: 2
            text: root.ok ? root.months[root.cal.viewM] + " " + root.cal.viewY : ""
            color: root.pal.text
            font.family: root.pal.uiFont
            font.pixelSize: root.pal.tBody + 4
            font.weight: Font.Medium
        }
        Row {
            anchors { right: parent.right; rightMargin: 2; verticalCenter: monthTitle.verticalCenter }
            spacing: 6
            Repeater {
                model: [{ t: "‹", d: -1 }, { t: "›", d: 1 }]
                delegate: Rectangle {
                    required property var modelData
                    width: 28; height: 28; radius: 14
                    color: (navMa.containsMouse ? root.pal.wash2 : root.pal.wash0)
                    transform: PressShrink { pal: root.pal; area: navMa }
                    Behavior on color { ColorAnimation { duration: root.pal.dFast } }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; anchors.verticalCenterOffset: -1; text: modelData.t; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody + 4 }
                    MouseArea { id: navMa; anchors.fill: parent; anchors.margins: -2; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (root.ok) root.cal.moveMonth(modelData.d) }
                }
            }
        }
        Row {
            id: head
            x: 0; y: 46
            Repeater {
                model: root.days
                delegate: Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    required property string modelData
                    width: root.cellW
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData
                    color: root.pal.mutedHi
                    font.family: root.pal.uiFont
                    font.pixelSize: root.pal.tCap
                }
            }
        }
        Grid {
            id: grid
            x: 0
            anchors.top: head.bottom; anchors.topMargin: 8
            columns: 7; spacing: 0
            readonly property int offset: root.ok ? (new Date(root.cal.viewY, root.cal.viewM, 1).getDay() + 6) % 7 : 0
            Repeater {
                model: root.ok ? 42 : 0
                delegate: Item {
                    id: cell
                    required property int index
                    readonly property date d: new Date(root.cal.viewY, root.cal.viewM, 1 - grid.offset + index)
                    readonly property bool inMonth: d.getMonth() === root.cal.viewM
                    readonly property bool isSel: root.cal.keyOf(d) === root.cal.keyOf(root.cal.sel)
                    readonly property bool isToday: root.cal.keyOf(d) === root.cal.keyOf(root.cal.today)
                    readonly property var evs: root.cal.dayMap[root.cal.keyOf(d)] || []
                    width: root.cellW; height: root.cellH

                    // today: the accent disc; the chosen day: a ring; the pointer: a soft disc
                    Rectangle {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -1
                        width: 30; height: 30; radius: 15
                        color: cell.isToday ? root.pal.accent : (cellMa.containsMouse ? root.pal.wash2 : "transparent")
                        transform: PressShrink { pal: root.pal; area: cellMa }
                        border.width: (cell.isSel && !cell.isToday) ? 1.2 : 0
                        border.color: Qt.alpha(root.pal.accent, 0.8)
                        Behavior on color { ColorAnimation { duration: root.pal.dFast } }
                    }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -1
                        text: cell.d.getDate()
                        color: cell.isToday ? root.pal.bg : root.pal.text
                        opacity: cell.inMonth ? 1 : 0.28
                        font.family: root.pal.uiFont
                        font.pixelSize: root.pal.tBody
                        font.weight: (cell.isToday || cell.isSel) ? Font.Medium : Font.Normal
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: root.cellH - 5
                        spacing: 2
                        Repeater {
                            model: Math.min(3, cell.evs.length)
                            delegate: Rectangle {
                                width: 3; height: 3; radius: 1.5
                                color: cell.isToday ? root.pal.bg : root.pal.accent
                                opacity: cell.inMonth ? 0.85 : 0.3
                            }
                        }
                    }
                    MouseArea {
                        id: cellMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.cal.sel = root.cal.midnight(cell.d)
                            if (!cell.inMonth) { root.cal.viewY = cell.d.getFullYear(); root.cal.viewM = cell.d.getMonth() }
                        }
                    }
                }
            }
        }
    }

    // one hairline between the two columns
    Rectangle {
        x: root.leftW + root.gutter / 2
        y: 6
        width: 1; height: root.height - 12
        color: root.pal.fill
    }

    // ------------------------------------------------------------ right: the chosen day
    Item {
        id: dayCol
        x: root.leftW + root.gutter
        y: 0
        width: root.width - x
        height: root.height

        // the big date, the weekday and the month beside it, the time at the far end
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            id: bigDate
            x: 0; y: -6
            text: root.ok ? root.cal.sel.getDate() : root.nowD.getDate()
            color: root.pal.accent
            font.family: root.pal.uiFont
            font.pixelSize: 58
            font.weight: Font.Medium
        }
        Column {
            anchors { left: bigDate.right; leftMargin: 14; verticalCenter: bigDate.verticalCenter; verticalCenterOffset: 2 }
            spacing: 1
            Text { font.features: ({ "zero": 1 }); font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                text: Qt.formatDate(root.ok ? root.cal.sel : root.nowD, "dddd")
                color: root.pal.text
                font.family: root.pal.uiFont
                font.pixelSize: root.pal.tBody + 3
                font.weight: Font.Medium
            }
            Text { font.features: ({ "zero": 1 }); font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                text: Qt.formatDate(root.ok ? root.cal.sel : root.nowD, "MMMM yyyy")
                color: root.pal.muted
                font.family: root.pal.uiFont
                font.pixelSize: root.pal.tBody
            }
        }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            anchors { right: parent.right; top: parent.top; topMargin: 6 }
            font.features: ({ "zero": 1 }); text: Qt.formatTime(root.nowD, Qt.locale().timeFormat(Locale.ShortFormat))
            color: root.pal.muted
            font.family: root.pal.uiFont
            font.pixelSize: root.pal.tBody + 1
        }

        // a calendar is connected: the day's events
        Item {
            visible: root.linked
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 80; bottom: parent.bottom }

            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                id: dayCount
                x: 0; y: 0
                text: !root.linked ? "" : (root.cal.selEvents.length === 0 ? "Free day" : root.cal.selEvents.length + (root.cal.selEvents.length === 1 ? " event" : " events"))
                color: root.pal.muted
                font.family: root.pal.uiFont
                font.pixelSize: root.pal.tCap
                font.letterSpacing: 0.4
            }
            Flickable {
                id: fl
                anchors { top: dayCount.bottom; topMargin: 10; left: parent.left; right: parent.right; bottom: foot.top; bottomMargin: 10 }
                clip: true
                contentHeight: col.implicitHeight
                RubberBand { pal: root.pal }
                Column {
                    id: col
                    width: fl.width
                    spacing: 8
                    Repeater {
                        model: root.linked ? root.cal.selEvents : []
                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            readonly property bool live: modelData.start * 1000 <= root.cal.now && modelData.end * 1000 > root.cal.now
                            readonly property bool past: modelData.end * 1000 < root.cal.now
                            width: col.width
                            height: Math.max(48, tx.implicitHeight + 20)
                            radius: root.pal.rMd
                            color: live ? Qt.alpha(root.pal.accent, 0.13) : root.pal.wash1
                            opacity: past ? 0.5 : 1
                            Rectangle {
                                x: 0; y: 10
                                width: 3; height: parent.height - 20; radius: 1.5
                                color: row.live ? root.pal.accent : Qt.alpha(root.pal.accent, 0.4)
                            }
                            Column {
                                id: tx
                                x: 16; y: 10
                                width: parent.width - 28 - marks.width - 6
                                spacing: 2
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: modelData.title
                                    font.strikeout: root.cal.isDone(modelData)
                                    color: root.pal.text
                                    font.family: root.pal.uiFont
                                    font.pixelSize: root.pal.tBody
                                    font.weight: Font.Medium
                                }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: modelData.allDay ? "All day" : root.cal.clock(modelData.start) + " – " + root.cal.clock(modelData.end)
                                    color: row.live ? root.pal.accent : root.pal.muted
                                    font.family: root.pal.uiFont
                                    font.pixelSize: root.pal.tCap
                                }
                            }
                            CalMarks {
                                id: marks
                                pal: root.pal; cal: root.cal; ev: modelData
                                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            }
                        }
                    }
                }
            }
            // the foot: the next task on the left, the way to the full calendar on the right
            Item {
                id: foot
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 6 }
                height: 26
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    anchors { left: parent.left; right: openTxt.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    elide: Text.ElideRight
                    visible: root.linked && root.cal.nextTask !== null && root.cal.nextTask !== undefined
                    text: root.linked && root.cal.nextTask ? "Next  ·  " + root.cal.nextTask.title + "  " + root.cal.clock(root.cal.nextTask.start) : ""
                    color: root.pal.muted
                    font.family: root.pal.uiFont
                    font.pixelSize: root.pal.tCap
                }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    id: openTxt
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    text: "Open calendar  ›"
                    color: root.pal.accent
                    opacity: openMa.containsMouse ? 1 : 0.8
                    transform: PressShrink { pal: root.pal; area: openMa }
                    font.family: root.pal.uiFont
                    font.pixelSize: root.pal.tCap
                    font.weight: Font.Medium
                    Behavior on opacity { NumberAnimation { duration: root.pal.dFast } }
                    MouseArea { id: openMa; anchors.fill: parent; anchors.margins: -8; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openFull() }
                }
            }
        }

        // no calendar connected yet
        Column {
            visible: !root.linked
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 96 }
            spacing: 10
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                width: parent.width
                wrapMode: Text.WordWrap
                text: "No calendar connected yet."
                color: root.pal.text
                font.family: root.pal.uiFont
                font.pixelSize: root.pal.tBody + 1
                font.weight: Font.Medium
            }
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                width: parent.width
                wrapMode: Text.WordWrap
                text: "Connect Google Calendar to see your events here."
                color: root.pal.muted
                font.family: root.pal.uiFont
                font.pixelSize: root.pal.tBody - 1
            }
            Rectangle {
                width: connectTxt.implicitWidth + 32; height: 32; radius: 16
                color: Qt.alpha(root.pal.accent, connectMa.containsMouse ? 0.26 : 0.15)
                transform: PressShrink { pal: root.pal; area: connectMa }
                Behavior on color { ColorAnimation { duration: root.pal.dFast } }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; id: connectTxt; anchors.centerIn: parent; text: "Connect"; color: root.pal.accent; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody - 1; font.weight: Font.Medium }
                MouseArea { id: connectMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openFull() }
            }
        }
    }
}
