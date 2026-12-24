import QtQuick
import QtQuick.Templates as T
import Lithic

// the open page's sections, hung under its line like a file's symbols: the one being read is
// marked as the page scrolls, and choosing one brings it to the top of the page
Item {
    id: root

    required property var hub
    required property var tree
    property bool shown: false
    property bool animate: true
    readonly property var sections: root.shown ? root.hub.outline : []
    readonly property int current: root.shown ? root.hub.outlineIndex : -1
    readonly property real rowHeight: manager.tone.engraved ? 26 : 32
    readonly property real textStart: manager.tone.engraved ? 55 : manager.tone.navText + 12

    width: parent ? parent.width : 0
    height: root.shown && root.sections.length >= 2 ? list.implicitHeight + 4 : 0
    clip: true
    visible: height > 0
    Behavior on height {
        enabled: root.animate
        NumberAnimation { duration: manager.tone.unfold; easing.type: manager.tone.ease; easing.bezierCurve: Lithic.curveMove }
    }

    // the thread the sections hang on, from under the page's mark to the last of them; every
    // part is placed by anchors, so a right-to-left language mirrors it
    Rectangle {
        visible: manager.tone.engraved
        anchors.left: parent.left
        anchors.leftMargin: 36
        y: 0
        width: 1
        height: Math.max(0, list.implicitHeight - root.rowHeight / 2)
        color: manager.tone.guide
    }

    Column {
        id: list
        width: parent.width

        Repeater {
            model: root.sections
            delegate: T.AbstractButton {
                id: line
                required property var modelData
                required property int index
                readonly property bool here: line.index === root.current
                width: list.width
                height: Math.max(root.rowHeight, title.implicitHeight + 10)
                hoverEnabled: true
                focusPolicy: Qt.TabFocus
                Accessible.role: Accessible.Button
                Accessible.name: Lithic.tr(line.modelData.name)
                onActiveFocusChanged: if (activeFocus) root.tree.reveal(line)
                onClicked: root.hub.chooseSection(line.index)
                Keys.onReturnPressed: line.clicked()
                Keys.onEnterPressed: line.clicked()
                Keys.onUpPressed: root.tree.step(line, -1)
                Keys.onDownPressed: root.tree.step(line, 1)

                background: Item {
                    CutRect {
                        anchors.fill: parent
                        anchors.leftMargin: manager.tone.engraved ? 46 : manager.tone.navText - 4
                        anchors.rightMargin: manager.tone.navEdge
                        part: "nav"
                        pressSource: line
                        fill: line.down ? manager.tone.press : manager.tone.hover
                        opacity: line.hovered || line.visualFocus ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: manager.tone.quick } }
                        FocusRing {
                            anchors.fill: parent
                            keyboardFocusVisible: line.visualFocus
                            part: "nav"
                        }
                    }
                }

                contentItem: Item {
                    Rectangle {
                        id: node
                        visible: manager.tone.engraved
                        anchors.left: parent.left
                        anchors.leftMargin: 36 - width / 2 + 0.5
                        anchors.verticalCenter: parent.verticalCenter
                        width: line.here ? 7 : 5
                        height: width
                        radius: width / 2
                        color: line.here ? manager.tone.accent : manager.tone.side
                        border.width: line.here ? 0 : 1
                        border.color: line.hovered ? Lithic.fg2 : manager.tone.guide
                        ChiselNumberBehavior on width { mark: true }
                        Behavior on color { ColorAnimation { duration: manager.tone.quick } }
                    }
                    Label {
                        id: title
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        anchors.left: parent.left
                        anchors.leftMargin: root.textStart + (manager.tone.engraved && line.hovered && !line.here ? 2 : 0)
                        anchors.right: parent.right
                        anchors.rightMargin: manager.tone.engraved ? 10 : manager.tone.navEdge + 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: Lithic.tr(line.modelData.name)
                        typeRole: manager.tone.engraved ? "caption" : "detail"
                        ink: line.here ? (manager.tone.engraved ? Lithic.fg : Lithic.goldInk) : line.hovered ? Lithic.fg2 : manager.tone.engraved ? Lithic.fg3 : Lithic.fg2
                        font.weight: !line.here ? Font.Normal : manager.tone.engraved ? Font.DemiBold : Font.Medium
                        Behavior on anchors.leftMargin { NumberAnimation { duration: manager.tone.travel; easing.type: manager.tone.ease; easing.bezierCurve: Lithic.curveMove } }
                        Behavior on ink { ColorAnimation { duration: manager.tone.quick } }
                    }
                }
            }
        }
    }
}
