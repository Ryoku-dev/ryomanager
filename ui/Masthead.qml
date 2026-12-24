import QtQuick
import QtQuick.Layouts
import Lithic
import "Pages.js" as Pages

Item {
    id: root
    readonly property bool engraved: manager.tone.engraved
    readonly property bool hero: manager.page.key === "system" || manager.page.key === "about"
    readonly property var folder: Pages.folders[manager.folderIndex]
    readonly property string category: folder?.name || "RyoManager"
    readonly property real progress: manager.readProgress
    readonly property int endRoom: 72
    implicitHeight: engraved ? 40 : 46

    IconButton {
        id: menu
        x: 8
        anchors.verticalCenter: parent.verticalCenter
        glyph: "menu"
        accessibleName: Lithic.tr("Open navigation")
        visible: !manager.wide
        onClicked: manager.focusSearch()
    }
    RowLayout {
        id: lead
        x: manager.wide ? 24 : 52
        width: root.width - x - root.endRoom
        y: root.engraved ? 2 : 0
        height: root.height - (root.engraved ? 12 : 0)
        spacing: 10
        Label {
            visible: root.engraved
            text: "§ " + (root.folder ? Pages.pad(manager.folderIndex + 1) + "." + Pages.pad(root.folder.pages.indexOf(manager.pageIndex) + 1) : "04")
            typeRole: "monoSm"
            ink: manager.tone.accent
            font.letterSpacing: 0.8
        }
        Label {
            text: (root.folder ? Lithic.tr(root.category) : root.category) + "  /  " + Lithic.tr(manager.page.name)
            typeRole: root.engraved ? "monoSm" : "detail"
            inkRole: "fg2"
            stamp: true
        }
        Label {
            visible: root.engraved && manager.showGloss && lead.width > 520
            text: (root.folder ? root.folder.gloss + "・" : "") + manager.page.gloss
            typeRole: "caption"
            font.pixelSize: 11
            font.letterSpacing: 1
            inkRole: "fg3"
        }
        Item { Layout.fillWidth: true }
        Label {
            visible: lead.width > 650 && !!manager.snapshot
            text: manager.snapshot ? Lithic.tr("%1 processes").arg(manager.snapshot.processCount) : ""
            typeRole: root.engraved ? "monoSm" : "detail"
            inkRole: "fg3"
            numeric: true
            stamp: true
        }
        Rectangle {
            visible: root.engraved && lead.width > 650
            implicitWidth: 3
            implicitHeight: 3
            color: Lithic.fg3
        }
        Label {
            id: clock
            visible: root.engraved
            text: Qt.formatTime(new Date(), "hh:mm")
            typeRole: "monoSm"
            font.letterSpacing: 1.2
            inkRole: "fg2"
            Timer {
                running: clock.visible
                repeat: true
                interval: 1000
                onTriggered: clock.text = Qt.formatTime(new Date(), "hh:mm")
            }
        }
    }
    Row {
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        IconButton { glyph: "refresh"; accessibleName: Lithic.tr("Refresh readings"); onClicked: manager.refresh() }
        IconButton { glyph: "close"; accessibleName: Lithic.tr("Close RyoManager"); onClicked: manager.close() }
    }
    // the ruler: a tick every 8 px, every fifth one tall, drawn once per size or ink
    Canvas {
        id: ruler
        visible: root.engraved
        anchors.leftMargin: lead.x
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.rightMargin: root.endRoom
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 2
        height: 7
        property color ink: Lithic.vein
        onInkChanged: requestPaint()
        onWidthChanged: requestPaint()
        onPaint: {
            const c = getContext("2d");
            c.reset();
            c.fillStyle = ruler.ink;
            for (let i = 0; i * 8 <= width; i++) {
                const tall = i % 5 === 0;
                c.fillRect(i * 8, tall ? 0 : 3, 1, tall ? 7 : 4);
            }
            c.fillRect(0, 6, width, 1);
        }
    }

    // where the page is read to
    Rectangle {
        visible: root.engraved && root.progress >= 0
        anchors.bottom: ruler.bottom
        x: ruler.x + Math.max(0, Math.min(1, root.progress)) * Math.max(0, ruler.width - width)
        width: 24
        height: 3
        color: manager.tone.accent
        Behavior on x {
            NumberAnimation { duration: manager.tone.quick; easing.type: Easing.OutCubic }
        }
    }
}
