import QtQuick
import QtQuick.Layouts
import Lithic
import "Pages.js" as Pages

// The same heading, illustration and strip of figures as a Hub settings sheet.
Item {
    id: head
    property string title: ""
    property string lead: ""
    property string stateLine: ""
    property var facts: []
    readonly property bool engraved: manager.tone.engraved
    readonly property bool hasArt: engraved && width >= 720
    readonly property bool plated: hasArt && (art.item as Plate)?.ready === true
    readonly property bool glossed: plated && manager.showGloss
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    Layout.topMargin: LithicTokens.space.s2
    implicitHeight: Math.max(words.implicitHeight, plated ? art.height : 0, glossed ? gloss.implicitHeight : 0)

    Column {
        id: words
        width: head.width - (head.plated ? art.width + (head.glossed ? 64 : 28) : 0)
        Label {
            width: parent.width
            text: head.title
            typeRole: "sentence"
            font.pixelSize: head.engraved ? 32 : token.pixelSize
            lineHeight: head.engraved ? 40 : token.lineHeight
            wrapMode: Text.Wrap
            elide: Text.ElideNone
        }
        Label {
            width: parent.width
            visible: !!text
            topPadding: 4
            text: head.lead
            inkRole: "fg2"
            wrapMode: Text.Wrap
        }
        Label {
            width: parent.width
            visible: !!text
            topPadding: 6
            text: head.stateLine
            typeRole: "detail"
            inkRole: "fg"
            wrapMode: Text.Wrap
        }
        Flow {
            width: parent.width
            topPadding: 16
            spacing: 16
            Repeater {
                model: head.facts
                delegate: Row {
                    required property var modelData
                    spacing: 6
                    Label {
                        text: modelData.label
                        typeRole: head.engraved ? "monoSm" : "detail"
                        inkRole: "fg3"
                        stamp: true
                    }
                    Label {
                        text: modelData.value
                        typeRole: head.engraved ? "monoSm" : "detail"
                        ink: modelData.lit ? manager.tone.accent : Lithic.fg
                        numeric: true
                    }
                }
            }
        }
    }
    Tategaki {
        id: gloss
        visible: head.glossed
        anchors.right: art.left
        anchors.rightMargin: 14
        y: 4
        gloss: manager.page.gloss
        category: Pages.folders[manager.folderIndex]?.gloss || ""
    }
    Loader {
        id: art
        visible: head.plated
        active: head.hasArt
        anchors.right: parent.right
        width: Math.min(256, head.width * 0.29)
        sourceComponent: Plate { about: manager.page.key === "about" }
    }
}
