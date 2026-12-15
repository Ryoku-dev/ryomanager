import QtQuick
import QtQuick.Layouts
import Lithic

Image {
    id: plate
    property bool about: false
    Layout.preferredWidth: 180
    Layout.preferredHeight: 110
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
    sourceSize: Qt.size(360, 220)
    visible: status === Image.Ready && manager.width >= 1000 && Lithic.design === "lithic"
    Component.onCompleted: manager.call("Plate", [about], src => plate.source = src)
}
