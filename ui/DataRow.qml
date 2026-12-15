import QtQuick
import QtQuick.Layouts
import Lithic

// Lithic rules a run of rows with hairlines. The round styles lay each row on the style's own
// plane instead (Material's segmented list, Adwaita's boxed list, Fluent's cards), so a caller
// says where the row stands in its run: the first and last take the group's outer corners.
Item {
    id: row
    property string title: ""
    property string detail: ""
    property string value: ""
    property bool interactive: false
    property bool first: true
    property bool last: true
    // a 24 square picture before the words, inside the row
    property alias leading: lead.data
    signal clicked()
    // what the plane's ripple reads; the point is kept, a released TapHandler forgets it
    readonly property bool down: tap.pressed
    property real pressX: 0
    property real pressY: 0
    readonly property var _s: Lithic.styleOf(row)
    readonly property bool _ruled: _s.look.rows === "ruled"
    readonly property real _side: _ruled ? 0 : _s.size.rowInset
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    implicitHeight: _ruled ? line.implicitHeight + 14
        : Math.max(detail ? _s.size.rowHeightTall : _s.size.rowHeight, line.implicitHeight + _s.size.rowPadding * 2)
    activeFocusOnTab: interactive
    Accessible.role: interactive ? Accessible.Button : Accessible.StaticText
    Accessible.name: [title, detail, value].filter(Boolean).join(", ")
    Accessible.onPressAction: if (interactive) clicked()
    Keys.onReturnPressed: if (interactive) clicked()
    Keys.onSpacePressed: if (interactive) clicked()
    HoverHandler { id: hover; enabled: row.interactive; cursorShape: Qt.PointingHandCursor }
    TapHandler {
        id: tap
        enabled: row.interactive
        onPressedChanged: if (pressed) { row.pressX = point.position.x; row.pressY = point.position.y }
        onTapped: row.clicked()
    }
    Rectangle {
        visible: row._ruled
        x: line.x
        width: line.width
        height: 1
        color: row.activeFocus ? Lithic.gold : Lithic.vein
    }
    RowPlane {
        id: plane
        visible: !row._ruled
        anchors.fill: parent
        first: row.first
        last: row.last
        acts: row.interactive
        hovered: hover.hovered
        held: tap.pressed
        focused: row.activeFocus
        pressSource: row.interactive ? row : null
    }
    Item {
        id: lead
        x: row._side
        width: childrenRect.width
        height: childrenRect.height
        anchors.verticalCenter: parent.verticalCenter
    }
    RowLayout {
        id: line
        x: lead.width > 0 ? lead.x + lead.width + (row._ruled ? LithicTokens.space.s3 : row._s.size.rowControlGap) : row._side
        width: row.width - x - row._side
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            BodyText {
                text: row.title
                typeRole: row._ruled ? "body" : "row"
                color: !row._ruled ? plane.ink : row.activeFocus || hover.hovered ? Lithic.goldInk : Lithic.fg
            }
            BodyText { text: row.detail; visible: !!text; typeRole: "detail"; muted: true }
        }
        Label {
            visible: !!text
            text: row.value
            numeric: true
            // a row's trailing value takes Material's trailing ink, onSurfaceVariant, at body size:
            // labelSmall made a reading such as a temperature, the point of the row, hard to read
            typeRole: row._ruled ? "body" : "detail"
            Layout.maximumWidth: line.width * 0.49
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignRight
        }
        Label { visible: row.interactive && row._ruled; text: "›"; color: Lithic.goldInk }
        Glyph {
            visible: row.interactive && !row._ruled
            name: "chevron_right"
            size: row._s.size.iconPlaqueIcon
            ink: Lithic.fg2
            Accessible.ignored: true
        }
    }
}
