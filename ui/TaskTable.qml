import QtQuick
import QtQuick.Layouts
import Lithic

// Keep the slab beside the viewport so it doesn't register and regroup the
// delegates as they scroll in and out. The list knows the actual row indices.
Item {
    id: table
    default property alias contents: viewport.data
    readonly property real inset: Lithic.style.look.engraved ? LithicTokens.space.s3 : 0
    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.minimumHeight: 0
    Layout.minimumWidth: 0

    Slab {
        anchors.fill: parent
        group: true
        inset: table.inset
    }
    Item {
        id: viewport
        anchors.fill: parent
        anchors.margins: table.inset
    }
}
