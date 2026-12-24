import QtQuick
import Lithic

// The Hub's engraved plate, rasterized once per ink and size on a worker.
// This also works with the native Qt software renderer, without ShaderEffect.
Item {
    id: plate
    property bool about: false
    readonly property color ink: Lithic.fg2
    readonly property int pixels: Math.round(width)
    readonly property bool ready: image.status === Image.Ready
    implicitHeight: image.height + credit.implicitHeight + 6
    onInkChanged: develop.restart()
    onAboutChanged: develop.restart()
    onPixelsChanged: develop.restart()
    Component.onCompleted: develop.restart()

    Timer {
        id: develop
        property int revision: 0
        interval: 50
        onTriggered: {
            const ticket = ++revision
            if (!plate.pixels) return
            manager.call("Plate", [plate.about, plate.pixels, plate.ink.toString()], src => {
                if (ticket === revision) image.source = src
            })
        }
    }
    Image {
        id: image
        width: parent.width
        height: Math.round(width / 1.6)
        asynchronous: true
        opacity: 0.92
    }
    Repeater {
        model: 4
        delegate: Item {
            required property int index
            x: index % 2 ? image.width - width : 0
            y: index > 1 ? image.height - height : 0
            width: 10
            height: 10
            Rectangle { y: parent.index > 1 ? 9 : 0; width: 10; height: 1; color: Lithic.edge }
            Rectangle { x: parent.index % 2 ? 9 : 0; width: 1; height: 10; color: Lithic.edge }
        }
    }
    Label {
        id: credit
        anchors.top: image.bottom
        anchors.topMargin: 6
        width: parent.width
        text: plate.about ? Lithic.tr("Farnese Atlas, MANN Naples · photo Roberto De Martino · public domain")
                          : Lithic.tr("Colossus of Constantine, Musei Capitolini · photo Daderot · CC0")
        typeRole: "monoSm"
        inkRole: "fg3"
        font.pixelSize: 9
        font.letterSpacing: 0.4
        wrapMode: Text.Wrap
        elide: Text.ElideNone
    }
}
