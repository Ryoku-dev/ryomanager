import QtQuick
import QtQuick.Layouts
import Lithic

// Hub's ruled section carries the count at its end. In designs without the
// engraved mark, keep that information alongside the heading.
RowLayout {
    id: head
    property alias title: section.text
    property string count: ""
    Layout.fillWidth: true
    spacing: LithicTokens.space.s3
    SectionTitle {
        id: section
        Layout.topMargin: 0
        mark: head.count
    }
    Label {
        visible: !!text && !Lithic.style.look.engraved
        typeRole: "detail"
        inkRole: "fg3"
        numeric: true
        text: head.count
    }
}
