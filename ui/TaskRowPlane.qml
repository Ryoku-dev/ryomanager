import QtQuick
import Lithic

// The Hub uses a quiet, tinted selection beneath the text of engraved rows.
// The other designs provide their own selection and group geometry.
RowPlane {
    id: plane
    readonly property bool engraved: Lithic.style.look.engraved
    readonly property color titleInk: selected && engraved ? Lithic.containerInk : ink
    readonly property color detailInk: selected ? titleInk : Lithic.fg2
    // as a button's background it ripples from the press in the styles that ripple
    pressSource: parent && parent.down !== undefined && parent.pressX !== undefined ? parent : null

    Binding on fill {
        when: plane.engraved && plane.selected
        value: plane.held ? Lithic.pressRow(Lithic.container)
            : plane.hovered ? Lithic.hoverPlane(Lithic.container) : Lithic.container
    }
    Rectangle {
        visible: plane.engraved && !plane.first
        anchors { left: parent.left; right: parent.right; margins: LithicTokens.space.s2 }
        height: Lithic.style.size.hairline
        color: Lithic.vein
    }
}
