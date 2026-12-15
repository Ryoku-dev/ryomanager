import QtQuick
import QtQuick.Layouts
import Lithic

ColumnLayout {
    id: panel
    property string title: ""
    // it holds a run of DataRows: outside Lithic they lie on planes of their own, so the slab
    // draws no card and gives them its whole width, and they stand the style's gap apart
    property bool rows: false
    readonly property bool _grouped: rows && slab.rowGroup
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
            spacing: panel._grouped ? Lithic.style.size.settingsRowGap : LithicTokens.space.s2
        }
    }
    Binding { target: slab; property: "group"; value: true; when: panel.rows }
    Binding { target: slab; property: "inset"; value: 0; when: panel._grouped }
}
