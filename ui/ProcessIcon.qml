import QtQuick
import Lithic

Item {
    id: icon
    required property var group
    required property var cache
    readonly property string key: group?.iconKey || ""
    property string image: ""

    function resolve() {
        const requested = key
        image = ""
        if (!requested || !cache) return
        if (cache.has(requested)) {
            image = cache.get(requested)
            return
        }
        manager.call("AppIcon", [requested], value => {
            cache.set(requested, value || "")
            if (key === requested) image = value || ""
        }, () => {})
    }
    onKeyChanged: Qt.callLater(resolve)
    Image {
        id: bitmap
        anchors.fill: parent
        source: icon.image
        sourceSize: Qt.size(width, height)
        asynchronous: true
        fillMode: Image.PreserveAspectFit
    }
    Glyph {
        visible: bitmap.status !== Image.Ready
        anchors.centerIn: parent
        name: icon.group?.key === "kernel" ? "memory" : icon.group?.unit ? "layers" : "terminal"
        size: icon.width
        ink: Lithic.fg2
    }
}
