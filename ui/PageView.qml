import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQ

Flickable {
    id: view
    default property alias contents: form.data
    contentHeight: form.implicitHeight + 40
    contentWidth: width
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    QQ.ScrollBar.vertical: QQ.ScrollBar {}
    ColumnLayout {
        id: form
        x: 24
        y: 16
        width: Math.max(1, view.width - 48)
        spacing: 14
    }
}
