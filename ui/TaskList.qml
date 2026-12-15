import QtQuick
import Lithic

// Keep live tables virtualized. Using a row count as the model lets a new
// sample update the visible delegates without resetting the scroll position.
ListView {
    id: list
    property string emptyMessage: ""
    clip: true
    reuseItems: true
    boundsBehavior: Flickable.StopAtBounds
    spacing: 2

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
        parent: list
        anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
        flickable: list
        z: 2
    }
}
