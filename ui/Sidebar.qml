import QtQuick
import Lithic
import "Pages.js" as Pages
import "Performance.js" as Performance

// Hub's folder and outline rows with RyoManager's own page and process search.
Rectangle {
    id: sidebar
    readonly property alias search: searchField
    readonly property string query: searchField.text.trim().toLowerCase()
    readonly property bool engraved: manager.tone.engraved
    property var opened: [true, true, true]
    color: manager.tone.side
    MouseArea { anchors.fill: parent; enabled: manager.drawerOpen }

    function expand(index, open) {
        opened = opened.map((value, i) => i === index ? open : value)
    }
    function step(from, direction) {
        const to = from.nextItemInFocusChain(direction > 0)
        if (to) to.forceActiveFocus(Qt.TabFocusReason)
    }
    function reveal(item) {
        if (!item || !item.visible || !tree.visible) return
        const y = item.mapToItem(tree.contentItem, 0, 0).y
        if (y < tree.contentY) tree.contentY = y
        else if (y + item.height > tree.contentY + tree.height)
            tree.contentY = y + item.height - tree.height
    }
    function follow() {
        if (manager.folderIndex >= 0) expand(manager.folderIndex, true)
        settle.restart()
    }
    Timer {
        id: settle
        interval: manager.tone.unfold + 1
        onTriggered: sidebar.reveal(tree.selected)
    }
    Item {
        id: head
        x: 12
        y: 8
        width: sidebar.width - 20
        height: sidebar.engraved ? 40 : 48
        RyokuMark {
            id: brand
            anchors.left: parent.left
            anchors.leftMargin: sidebar.engraved ? 2 : manager.tone.nav.navInset
            anchors.verticalCenter: parent.verticalCenter
            width: 20
            height: 18
            ink: Lithic.fg
            accent: manager.tone.accent
        }
        Label {
            anchors.left: brand.right
            anchors.leftMargin: 10
            anchors.right: fold.left
            anchors.verticalCenter: parent.verticalCenter
            text: "RyoManager" + (sidebar.engraved && manager.showGloss ? "  管理" : "")
            typeRole: sidebar.engraved ? "group" : "section"
            inkRole: sidebar.engraved ? "fg2" : "fg"
            stamp: true
        }
        IconButton {
            id: fold
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            readonly property bool anyOpen: sidebar.opened.some(Boolean)
            small: true
            glyph: anyOpen ? "unfold_less" : "unfold_more"
            accessibleName: anyOpen ? Lithic.tr("Close every folder") : Lithic.tr("Open every folder")
            enabled: !sidebar.query
            onClicked: sidebar.opened = sidebar.opened.map(() => !anyOpen)
        }
    }

    Search {
        id: searchField
        x: sidebar.engraved ? 10 : 12
        y: head.y + head.height + (sidebar.engraved ? 2 : 4)
        width: sidebar.width - x * 2
        height: sidebar.engraved ? 36 : Math.min(44, implicitHeight)
        placeholderText: Lithic.tr("Search")
        accessibleName: Lithic.tr("Search pages and processes")
        shortcutHint: "Ctrl K"
        selectByMouse: true
        onAccepted: if (results.currentItem) results.currentItem.open()
        Keys.onDownPressed: if (sidebar.query) results.incrementCurrentIndex(); else folders.itemAt(0).header.forceActiveFocus(Qt.TabFocusReason)
        Keys.onUpPressed: results.decrementCurrentIndex()
        Keys.onEscapePressed: { clear(); manager.focusPage() }
    }

    Flickable {
        id: tree
        anchors.top: searchField.bottom
        anchors.topMargin: 12
        anchors.bottom: foot.top
        anchors.bottomMargin: 8
        x: sidebar.engraved ? 2 : 0
        // rows stop short of the scroll rail's grab area, which reaches s2 past the rail
        width: sidebar.width - (treeRail.visible ? treeRail.implicitWidth + LithicTokens.space.s2 : 8)
        visible: !sidebar.query
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: width
        contentHeight: column.implicitHeight
        property Item selected: null

        Column {
            id: column
            width: tree.width
            // Material's folders are one segmented group, their rows 2 apart
            spacing: manager.tone.segmented ? 0 : 6
            Repeater {
                id: folders
                model: Pages.folders
                delegate: Column {
                    id: branch
                    required property int index
                    required property var modelData
                    readonly property alias header: headRow
                    readonly property bool expanded: sidebar.opened[index]
                    readonly property bool current: manager.folderIndex === index
                    width: column.width

                    NavRow {
                        id: headRow
                        width: parent.width
                        folder: true
                        expanded: branch.expanded
                        holdsSelection: branch.current && !expanded
                        numeral: Pages.pad(branch.index + 1)
                        text: Lithic.tr(branch.modelData.name)
                        gloss: branch.modelData.gloss
                        glyph: branch.modelData.glyph
                        groupFirst: branch.index === 0
                        groupLast: branch.index === folders.count - 1 && !branch.expanded
                        trailing: String(branch.modelData.pages.length)
                        onClicked: sidebar.expand(branch.index, !expanded)
                        onFolded: open => sidebar.expand(branch.index, open)
                        onStepped: direction => sidebar.step(headRow, direction)
                        onActiveFocusChanged: if (activeFocus) sidebar.reveal(headRow)
                    }

                    Item {
                        width: parent.width
                        height: branch.expanded ? leaves.implicitHeight + 4 : 0
                        visible: height > 0
                        clip: true
                        Behavior on height {
                            NumberAnimation {
                                duration: manager.tone.unfold
                                // the round designs unfold on their style's curve, which never
                                // passes its end: a height that moves the rows below must not bob
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: sidebar.engraved ? Lithic.curveMove : Lithic.curve
                            }
                        }
                        Rectangle {
                            visible: sidebar.engraved
                            x: 16
                            width: 1
                            readonly property var last: pages.itemAt(pages.count - 1)
                            height: last ? last.y + last.lineHeight / 2 : 0
                            color: branch.current ? manager.tone.guideLit : manager.tone.guide
                        }
                        Column {
                            id: leaves
                            width: parent.width
                            Repeater {
                                id: pages
                                model: branch.modelData.pages
                                delegate: Column {
                                    id: leaf
                                    required property int modelData
                                    required property int index
                                    readonly property var entry: Pages.pages[modelData]
                                    readonly property real lineHeight: page.height
                                    width: leaves.width
                                    NavRow {
                                        id: page
                                        width: parent.width
                                        depth: 1
                                        groupLast: branch.index === folders.count - 1 && leaf.index === pages.count - 1
                                        text: Lithic.tr(leaf.entry.name)
                                        gloss: leaf.entry.gloss
                                        glyph: sidebar.engraved ? "" : leaf.entry.glyph
                                        selected: manager.pageIndex === leaf.modelData
                                        onClicked: manager.navigate(leaf.entry.key)
                                        onFolded: {
                                            branch.header.forceActiveFocus(Qt.TabFocusReason)
                                            sidebar.expand(branch.index, false)
                                        }
                                        onStepped: direction => sidebar.step(page, direction)
                                        onActiveFocusChanged: if (activeFocus) sidebar.reveal(page)
                                        onSelectedChanged: if (selected) tree.selected = page
                                    }
                                    NavOutline {
                                        hub: manager
                                        tree: sidebar
                                        shown: page.selected
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    ScrollRail {
        id: treeRail
        anchors.right: parent.right
        anchors.top: tree.top
        anchors.bottom: tree.bottom
        flickable: tree
        visible: overflowing && tree.visible
    }

    ListView {
        id: results
        anchors.fill: tree
        visible: !!sidebar.query
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        // Keep results stable as live processes move in and out of the sample.
        property var matches: []
        Connections {
            target: sidebar
            function onQueryChanged() {
                const q = sidebar.query
                const devices = q && manager.snapshot ? Performance.resources(manager.snapshot)
                    .map(device => ({key:device.id, name:device.label})) : []
                results.matches = !q ? [] : Pages.search(q, devices)
                    .concat((manager.snapshot?.groups || []).filter(g => g.name.toLowerCase().includes(q))
                        .slice(0, 30).map(g => ({name:g.name, group:g.key})))
                results.currentIndex = results.count ? 0 : -1
            }
        }
        model: matches
        delegate: NavRow {
            id: result
            required property var modelData
            width: results.width
            required property int index
            text: modelData.group !== undefined ? modelData.name : Lithic.tr(modelData.name)
            glyph: modelData.glyph || "apps"
            groupFirst: index === 0
            groupLast: index === results.count - 1
            trailing: modelData.parentName ? Lithic.tr(modelData.parentName) : ""
            selected: ListView.isCurrentItem
            onClicked: open()
            onStepped: direction => direction > 0 ? results.incrementCurrentIndex() : results.decrementCurrentIndex()
            function open() {
                const item = modelData
                if (item.group !== undefined) manager.openGroup(item.group)
                else manager.navigate(item.key)
            }
        }
        Label {
            anchors.centerIn: parent
            visible: !results.count
            text: Lithic.tr("No matches")
            inkRole: "fg3"
        }
    }

    NavRow {
        id: foot
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        // a segment lines up with the tree's own
        x: manager.tone.segmented ? 0 : 4
        width: parent.width - 8 - x
        text: Lithic.tr("About")
        glyph: "info"
        trailing: manager.version.split(" ")[0]
        selected: manager.page.key === "about"
        onClicked: manager.navigate("about")
        onStepped: direction => sidebar.step(foot, direction)
        Rectangle {
            // a segmented row stands apart by its own tone
            visible: !manager.tone.segmented
            anchors.bottom: parent.top
            anchors.bottomMargin: 4
            x: 8
            width: parent.width - x * 2
            height: 1
            color: manager.tone.guide
        }
    }
}
