import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQ
import Lithic
import "Format.js" as F

Flickable {
    id: map
    required property var drives
    required property var regions
    property double selected: -1
    readonly property double total: regions.reduce((sum, r) => sum + r.size, 0)
    readonly property bool preview: selected < 0
    signal chosen(var region)

    implicitHeight: cells.height + 12
    contentWidth: cells.width
    contentHeight: height
    clip: true
    flickableDirection: Flickable.HorizontalFlick
    boundsBehavior: Flickable.StopAtBounds
    QQ.ScrollBar.horizontal: QQ.ScrollBar { policy: QQ.ScrollBar.AsNeeded }

    function move(index) {
        const next = (index + buttons.count) % buttons.count
        buttons.itemAt(next).forceActiveFocus(Qt.TabFocusReason)
        chosen(regions[next])
    }

    Row {
        id: cells
        y: 4
        spacing: 4
        // Keep even a tiny boot partition large enough to select.
        readonly property real minimum: 106
        readonly property real remaining: Math.max(0, map.width - (minimum + spacing) * buttons.count + spacing)
        Repeater {
            id: buttons
            model: map.regions.length
            Plaque {
                id: cell
                required property int index
                readonly property var region: map.regions[index] || {}
                readonly property bool current: region.offset === map.selected
                width: cells.minimum + cells.remaining * (region.size || 0) / Math.max(1, map.total)
                height: labels.implicitHeight + 20
                topPadding: 10
                bottomPadding: 10
                // Material draws the tile as a pill: its name, check and bar keep 8 clear of the
                // end's curve at the padding's height (the desktop's Material components page,
                // "No text inside a corner's curve")
                readonly property real bend: controlCut > topPadding
                    ? controlCut - Math.sqrt(controlCut ** 2 - (controlCut - topPadding) ** 2) : 0
                leftPadding: Math.max(sideInset, Math.ceil(bend + LithicTokens.space.s2))
                rightPadding: leftPadding
                kind: current ? "tonal" : region.kind === "free" ? "line" : "quiet"
                small: true
                focusPolicy: map.preview ? Qt.NoFocus : current ? Qt.StrongFocus : Qt.ClickFocus
                accessibleName: map.drives.regionName(region) + " " + F.bytes(region.size)
                Accessible.role: Accessible.RadioButton
                Accessible.checked: current
                onClicked: if (!map.preview) map.chosen(region)
                Keys.onLeftPressed: map.move(index - 1)
                Keys.onRightPressed: map.move(index + 1)
                onActiveFocusChanged: {
                    if (!activeFocus) return
                    if (x < map.contentX) map.contentX = x
                    else if (x + width > map.contentX + map.width) map.contentX = x + width - map.width
                }
                contentItem: ColumnLayout {
                    id: labels
                    spacing: 2
                    RowLayout {
                        Layout.fillWidth: true
                        Label {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            typeRole: "label"
                            ink: cell.ink
                            text: map.drives.regionName(cell.region)
                        }
                        Glyph {
                            visible: cell.current
                            ink: Lithic.goldInk
                            size: Lithic.style.size.plaqueIconSmall
                            name: "check"
                            Accessible.ignored: true
                        }
                    }
                    Label {
                        Layout.fillWidth: true
                        typeRole: "detail"
                        ink: cell.ink
                        text: F.bytes(cell.region.size) + (cell.region.fs ? " · " + cell.region.fs : "")
                    }
                    Blade {
                        Layout.fillWidth: true
                        fraction: cell.region.used ? cell.region.used / cell.region.size : 0
                        fill: cell.current ? Lithic.goldInk : cell.ink
                    }
                }
            }
        }
    }
}
