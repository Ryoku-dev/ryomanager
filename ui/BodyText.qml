import QtQuick
import QtQuick.Layouts
import Lithic

Label {
    property bool muted: false
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    inkRole: muted ? "fg2" : "fg"
    wrapMode: Text.Wrap
}
