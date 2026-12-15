import QtQuick
import QtQuick.Layouts
import Lithic

ColumnLayout {
    id: panel
    property string title: ""
    property alias inset: slab.inset
    property alias spacingInside: form.spacing
    default property alias contents: form.data
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Lithic.style.size.slabTitleGap

    SectionTitle {
        visible: !!panel.title
        text: panel.title
    }
    Slab {
        id: slab
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        ColumnLayout {
            id: form
            width: parent.width
            spacing: LithicTokens.space.s2
        }
    }
}
