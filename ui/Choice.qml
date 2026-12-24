import QtQuick
import Lithic

Item {
    id: choice
    property int currentIndex: 0
    property alias options: picker.options
    signal selected(int index)
    // the picker's own width is a fixed minimum; a longer translated choice still shows whole
    readonly property var size: Lithic.styleOf(choice).size
    implicitWidth: Math.max(picker.implicitWidth, Math.ceil(shown.implicitWidth) + 2 * size.pickerInset
                            + size.pickerArrowGap + size.pickerArrow)
    implicitHeight: picker.implicitHeight
    Label { id: shown; visible: false; text: picker.value }
    Picker {
        id: picker
        anchors.fill: parent
        Accessible.name: choice.Accessible.name
        Binding on currentIndex { value: choice.currentIndex }
        // the option already shown is no new choice: Processes would scroll back to the top
        onActivated: index => {
            if (index !== choice.currentIndex) choice.selected(index)
            currentIndex = choice.currentIndex
        }
    }
}
