import QtQuick
import Lithic

// Keep live tables virtualized. Using a row count as the model lets a new
// sample update the visible delegates without resetting the scroll position.
ListView {
    id: list
    property string emptyMessage: ""
    // the rail's grab area reaches s2 past its edge, so the rows stop short of it
    readonly property real railWidth: rail.visible ? rail.implicitWidth + LithicTokens.space.s2 : 0
    clip: true
    reuseItems: true
    boundsBehavior: Flickable.StopAtBounds
    spacing: Lithic.style.look.engraved ? 0 : Lithic.style.size.settingsRowGap

    Label {
        anchors.centerIn: parent
        width: parent.width
        visible: list.count === 0
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: list.emptyMessage
        inkRole: "fg2"
    }
    ScrollRail {
        id: rail
        parent: list
        anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
        flickable: list
        z: 2
    }
}
