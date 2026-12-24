import QtQuick
import QtQuick.Layouts
import Lithic

// Hub's ruled section carries the count at its end. In designs without the
// engraved mark, keep that information alongside the heading.
RowLayout {
    id: head
    property alias title: section.text
    property string count: ""
    // shown instead when the count would run into the title
    property string brief: count
    readonly property string shownCount: width >= section.implicitWidth + full.implicitWidth + 3 * spacing ? count : brief
    Layout.fillWidth: true
    spacing: LithicTokens.space.s3
    Label { id: full; visible: false; typeRole: "monoSm"; text: head.count }
    SectionTitle {
        id: section
        Layout.topMargin: 0
        mark: head.shownCount
    }
    Label {
        visible: !!text && !Lithic.style.look.engraved
        typeRole: "detail"
        inkRole: "fg3"
        numeric: true
        text: head.shownCount
    }
}
