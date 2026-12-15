import QtQuick
import Lithic

Plaque {
    property bool primary: false
    property bool danger: false
    kind: danger ? "dangerLine" : primary ? "gold" : "tonal"
    small: true
}
