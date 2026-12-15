import QtQuick
import QtQuick.Layouts
import Lithic

Slab {
    id: panel
    property string title: ""
    default property alias contents: form.data
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    inset: 16
    ColumnLayout {
        id: form
        width: parent.width
        spacing: 10
        Label {
            visible: !!panel.title
            Layout.fillWidth: true
            typeRole: "group"
            text: panel.title
        }
    }
}
