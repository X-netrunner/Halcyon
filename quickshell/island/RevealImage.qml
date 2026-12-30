import QtQuick

// A picture that changes by revealing the new one over the old (MaskReveal). The old copy is dropped afterwards.
Item {
    id: ri
    property var pal
    property url source
    property size sourceSize
    readonly property int status: front.status

    function load() {
        if (front.status === Image.Ready) back.source = front.source
        front.source = source
        if (source.toString() === "") back.source = ""
        else if (front.status === Image.Ready) top.play()      // already cached: no status change will follow
    }
    onSourceChanged: load()
    Component.onCompleted: load()

    Image {
        id: back
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize: ri.sourceSize
    }
    MaskReveal {
        id: top
        pal: ri.pal
        anchors.fill: parent
        onFinished: back.source = ""
        Image {
            id: front
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize: ri.sourceSize
            onStatusChanged: {
                if (status === Image.Ready) top.play()
                else if (status === Image.Error) back.source = ""      // never leave the last song's cover up
            }
        }
    }
}
