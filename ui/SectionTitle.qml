import QtQuick
import QtQuick.Layouts
import Lithic

Section {
    id: heading
    property alias text: heading.title
    property int index: 0
    property int total: 0

    Layout.fillWidth: true
    Layout.minimumWidth: 0
    Layout.topMargin: LithicTokens.space.s2
    implicitHeight: Math.max(0, Lithic.typeStyle(Lithic.style.look.layer ? "group" : "section").lineHeight)
    ruled: true
    mark: index && total ? String(index).padStart(2, "0") + " / " + String(total).padStart(2, "0") : ""
}
