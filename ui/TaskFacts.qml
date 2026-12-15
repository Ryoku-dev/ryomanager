import QtQuick
import QtQuick.Layouts
import Lithic

ColumnLayout {
    id: block
    required property var facts
    Layout.fillWidth: true
    spacing: 8
    Repeater {
        model: block.facts.length
        delegate: RowLayout {
            id: row
            required property int index
            readonly property var pair: block.facts[index] || []
            visible: pair[1] != null && pair[1] !== ""
            Layout.fillWidth: true
            spacing: 12
            Label {
                Layout.preferredWidth: 108
                Layout.alignment: Qt.AlignTop
                typeRole: "detail"
                text: row.pair[0] || ""
                wrapMode: Text.Wrap
            }
            Label {
                Layout.fillWidth: true
                typeRole: "body"
                text: row.pair[1] ?? ""
                wrapMode: Text.Wrap
                elide: Text.ElideNone
                numeric: true
            }
        }
    }
}
