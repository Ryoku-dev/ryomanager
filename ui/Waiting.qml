import QtQuick
import Lithic

// A read the reader waits on. Nothing for the first second (three in Adwaita, as GNOME's HIG
// says), then the style's Working above a word for what is happening: Lithic's long work, a
// 48 loading shape in Material, a 32 spinner or ring in Adwaita and Fluent. A quick read
// never flashes.
Column {
    id: root
    property bool active: false
    property string text: ""
    property bool _late: false
    readonly property bool showing: active && _late
    visible: showing
    spacing: LithicTokens.space.s2
    Accessible.role: Accessible.Indicator
    Accessible.name: text

    onActiveChanged: _late = false
    Timer {
        running: root.active && !root._late
        interval: Lithic.style.id === "adwaita" ? 3000 : 1000
        onTriggered: root._late = true
    }
    Working {
        anchors.horizontalCenter: parent.horizontalCenter
        active: root.showing
        size: Lithic.style.id === "material" ? 48 : 32
    }
    Label {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: root.text
        inkRole: "fg2"
    }
}
