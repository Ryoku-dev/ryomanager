import QtQuick
import Lithic

Item {
    id: choice
    property int currentIndex: 0
    property alias options: picker.options
    signal selected(int index)
    implicitWidth: picker.implicitWidth
    implicitHeight: picker.implicitHeight
    Picker {
        id: picker
        anchors.fill: parent
        Accessible.name: choice.Accessible.name
        Binding on currentIndex { value: choice.currentIndex }
        onActivated: index => {
            choice.selected(index)
            currentIndex = choice.currentIndex
        }
    }
}
