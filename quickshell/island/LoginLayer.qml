import QtQuick

// Puts the picked layout on the screen (hearth / ledger / glance / custom): the dimming sheet (look.dim) and the layout. "classic" draws nothing here; the host's own classic items stay.
//   LoginLayer { anchors.fill: parent; host: <a LoginState> }
// The layout is made with createObject() and `host` as an INITIAL property, so none of its parts ever sees a host that is not there yet.
Item {
    id: layer
    property var host
    readonly property string kind: host ? host.layout : "classic"
    readonly property bool active: kind === "hearth" || kind === "ledger" || kind === "glance" || kind === "custom"
    property var item: null
    opacity: host ? host.appear * (1 - host.exitT) : 1
    function focusInput() { if (item) item.focusInput() }

    function build() {
        if (item) { item.destroy(); item = null }
        if (!active || !host) return
        var c = kind === "hearth" ? cHearth : (kind === "ledger" ? cLedger : (kind === "glance" ? cGlance : cCustom))
        var o = c.createObject(holder, { host: layer.host })
        if (!o) return
        o.width = Qt.binding(function () { return holder.width })
        o.height = Qt.binding(function () { return holder.height })
        item = o
    }
    onKindChanged: build()
    onHostChanged: build()
    Component.onCompleted: build()

    Rectangle {
        anchors.fill: parent
        visible: parent.active && host.dim > 0.005
        gradient: AccentWash { base: host && host.pal ? host.pal.bg : "transparent"; accent: host && host.pal ? host.pal.accent : "transparent" }
        opacity: host ? host.dim : 0
    }
    Item {
        id: holder
        anchors.fill: parent
    }
    Component { id: cHearth; LoginHearth {} }
    Component { id: cLedger; LoginLedger {} }
    Component { id: cGlance; LoginGlance {} }
    Component { id: cCustom; LoginCustom {} }
}
