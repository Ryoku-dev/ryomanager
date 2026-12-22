import QtQuick
import Lithic

Item {
    id: icon
    required property var group
    required property var cache
    property string method: "AppIcon"
    readonly property string key: group?.iconKey || ""
    property string image: ""
    property bool insideViewport: true
    readonly property bool symbolsAvailable: Qt.fontFamilies().includes(Lithic.font.icons)

    function resolve() {
        // called late, when the window can be gone already
        if (typeof manager === "undefined" || !manager) return
        const requested = key
        image = ""
        if (!requested || !cache) return
        if (cache.has(requested)) {
            image = cache.get(requested)
            return
        }
        manager.call(method, [requested], value => {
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
    // A missing desktop icon still leaves the app distinguishable, even if
    // the host has no Material Symbols font installed.
    CutRect {
        id: monogram
        anchors.fill: parent
        visible: icon.insideViewport && bitmap.status !== Image.Ready && !!icon.group
            && (icon.group.category === "apps" || !icon.symbolsAvailable)
        part: "row"
        cut: LithicTokens.cut.token
        fill: Lithic.container
        Label {
            anchors.centerIn: parent
            typeRole: icon.width > 26 ? "row" : "label"
            text: (icon.group?.name || "?").slice(0, 1).toUpperCase()
            ink: Lithic.containerInk
        }
    }
    Glyph {
        visible: icon.insideViewport && !!icon.group && bitmap.status !== Image.Ready && !monogram.visible
        anchors.centerIn: parent
        name: icon.group?.key === "kernel" ? "memory" : icon.group?.unit ? "layers" : "terminal"
        size: icon.width
        ink: Lithic.fg2
    }
}
