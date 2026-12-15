import QtQuick
import QtQuick.Layouts
import Lithic

Item {
    id: row
    property string title: ""
    property string detail: ""
    property string value: ""
    property bool interactive: false
    signal clicked()
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    implicitHeight: line.implicitHeight + 14
    activeFocusOnTab: interactive
    Accessible.role: interactive ? Accessible.Button : Accessible.StaticText
    Accessible.name: [title, detail, value].filter(Boolean).join(", ")
    Accessible.onPressAction: if (interactive) clicked()
    Keys.onReturnPressed: if (interactive) clicked()
    Keys.onSpacePressed: if (interactive) clicked()
    HoverHandler { id: hover; enabled: row.interactive; cursorShape: Qt.PointingHandCursor }
    TapHandler { enabled: row.interactive; onTapped: row.clicked() }
    Rectangle {
        width: parent.width
        height: 1
        color: row.activeFocus ? Lithic.gold : Lithic.vein
    }
    RowLayout {
        id: line
        width: parent.width
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            BodyText {
                text: row.title
                color: row.activeFocus || hover.hovered ? Lithic.goldInk : Lithic.fg
            }
            BodyText { text: row.detail; visible: !!text; typeRole: "detail"; muted: true }
        }
        Label {
            visible: !!text
            text: row.value
            numeric: true
            Layout.maximumWidth: row.width * 0.49
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignRight
        }
        Label { visible: row.interactive; text: "›"; color: Lithic.goldInk }
    }
}
