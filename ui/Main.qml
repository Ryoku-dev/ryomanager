import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQ
import Lithic

Window {
    id: manager
    visible: true
    title: "RyoManager"
    color: Lithic.ground
    width: Math.min(1380, Math.round(Screen.desktopAvailableWidth * 0.9))
    height: Math.min(860, Math.round(Screen.desktopAvailableHeight * 0.9))
    minimumWidth: 680
    minimumHeight: 540

    readonly property var pages: [
        ["system", "Overview", "hardware kernel uptime", "OverviewPage"],
        ["performance", "Performance", "cpu memory graphics gpu disk network energy temperature sensors", "PerformancePage"],
        ["processes", "Processes", "task tree priority suspend resume stop end", "ProcessesPage"],
        ["history", "History", "events record activity journal", "HistoryPage"],
        ["connections", "Connections", "tcp udp ports listening firewall block", "ConnectionsPage"],
        ["files", "Open files", "owner handles folder lock", "FilesPage"],
        ["services", "Services", "units running failed", "ServicesPage"],
        ["startup", "Startup", "login sign-in autostart launch environment variables", "StartupPage"],
        ["storage", "Storage", "drives volumes format partitions scan folders trash apps packages", "StoragePage"],
        ["power", "Power", "profile balance battery charge sleep governor", "PowerPage"],
        ["about", "About", "version license updates", "AboutPage"]
    ]
    property int pageIndex: 0
    property string subpage: ""
    property int targetPid: 0
    property double targetStart: 0
    property string targetGroup: ""
    property var pendingInspection: null
    property var snapshot: null
    property var samples: []
    property int interval: 1000
    onIntervalChanged: refresh()
    onVisibilityChanged: if (visibility !== Window.Minimized && snapshot) refresh()
    property bool collecting: false
    property int serial: 0
    property int generation: 0
    readonly property var pending: new Map()
    signal eventReceived(string name, var data)

    function call(name, args, done, failed) {
        const id = ++serial
        pending.set(id, {done, failed, owner: name === "Snapshot" ? -1 : generation})
        nativeBridge.call(id, name, JSON.stringify(args || []))
    }

    function copy(text) { nativeBridge.copy(text) }
    function localPath(url) { return nativeBridge.localPath(url) }
    function notify(text) {
        toastText.text = text
        toastTimer.restart()
    }
    function confirm(title, description, done, requiredText) {
        question.show(title, description, done, false, requiredText || "", "")
    }
    function prompt(title, description, initial, done) {
        question.show(title, description, done, true, "", initial)
    }
    function navigate(link) {
        const slash = link.indexOf("/")
        const key = slash < 0 ? link : link.slice(0, slash)
        const i = pages.findIndex(p => p[0] === key)
        if (i < 0 || question.visible) return
        search.clear()
        pendingInspection = null
        const section = slash < 0 ? "" : link.slice(slash + 1)
        const switching = i !== pageIndex || !stage.item
        if (switching) stage.source = ""
        if (switching || (key === "storage" && (subpage || "drives") !== (section || "drives"))) ++generation
        pageIndex = i
        subpage = section
        if (switching) stage.source = pages[i][3] + ".qml"
        stage.forceActiveFocus()
    }
    function inspect(pid, start) {
        targetGroup = ""
        navigate("processes")
        // A connection or open file may be newer than the last process sample.
        pendingInspection = {pid, start}
        refresh()
    }
    function openGroup(key) {
        targetPid = 0
        targetGroup = key
        navigate("processes")
    }
    function refresh() {
        if (collecting) return
        collecting = true
        call("Snapshot", [], next => {
            collecting = false
            const point = Object.assign({}, next)
            delete point.groups
            samples = samples.slice(-59).concat([point])
            snapshot = next
            if (pendingInspection && pages[pageIndex][0] === "processes") {
                targetStart = pendingInspection.start
                targetPid = pendingInspection.pid
            }
            pendingInspection = null
        }, error => {
            collecting = false
            pendingInspection = null
            notify(error)
        })
    }

    Connections {
        target: nativeBridge
        function onResponse(id, data, problem) {
            const job = manager.pending.get(id)
            manager.pending.delete(id)
            if (!job) return
            // A page may have closed while a device or package query was in flight.
            if (job.owner >= 0 && job.owner !== manager.generation) {
                if (problem) manager.notify(problem)
                return
            }
            if (problem) {
                if (job.failed) job.failed(problem)
                else manager.notify(problem)
            } else if (job.done) job.done(JSON.parse(data))
        }
        function onBackendEvent(name, data) { manager.eventReceived(name, JSON.parse(data)) }
        function onNavigate(page) { manager.navigate(page) }
        function onAppearanceChanged() { Lithic.reload() }
    }
    Component.onCompleted: {
        navigate(initialPage || "system")
        if (!stage.item) navigate("system")
        refresh()
    }
    Timer {
        running: manager.visible && manager.visibility !== Window.Minimized
        interval: manager.interval
        repeat: true
        onTriggered: manager.refresh()
    }

    Shortcut { sequence: "Ctrl+K"; onActivated: { search.forceActiveFocus(); search.selectAll() } }
    Shortcut { sequence: "Ctrl+F"; enabled: ![2, 4, 6].includes(manager.pageIndex); onActivated: search.forceActiveFocus() }
    Shortcut { sequence: "Alt+Left"; onActivated: manager.navigate("system") }
    Shortcut { sequence: "Ctrl+Q"; onActivated: manager.close() }
    Shortcut { sequence: "F5"; onActivated: manager.refresh() }

    RowLayout {
        anchors.fill: parent
        spacing: 0
        Rectangle {
            color: Lithic.stone1
            Layout.preferredWidth: manager.width < 880 ? 176 : 218
            Layout.fillHeight: true
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 12
                RowLayout {
                    Layout.leftMargin: 6
                    Layout.preferredHeight: 40
                    spacing: 10
                    Image { source: "qrc:/appicon.png"; sourceSize: Qt.size(30, 30) }
                    Label { text: "RyoManager"; typeRole: "group" }
                }
                Search {
                    id: search
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    placeholderText: "Search"
                    shortcutHint: manager.width < 880 ? "" : "Ctrl K"
                    selectByMouse: true
                    onAccepted: if (nav.count) nav.currentItem.open()
                    Keys.onDownPressed: nav.incrementCurrentIndex()
                    Keys.onUpPressed: nav.decrementCurrentIndex()
                    Keys.onEscapePressed: { clear(); stage.forceActiveFocus() }
                }
                ListView {
                    id: nav
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 3
                    boundsBehavior: Flickable.StopAtBounds
                    readonly property string query: search.text.trim().toLowerCase()
                    // Hold search results steady while live usage changes their ordering.
                    property var matches: []
                    onQueryChanged: matches = (manager.snapshot?.groups || []).filter(g => g.name.toLowerCase().includes(query))
                                              .slice(0, 30).map(g => ({name: g.name, key: g.key}))
                    model: {
                        const list = manager.pages.map((p, i) => ({name: p[1], index: i, terms: p.join(" ").toLowerCase()}))
                        if (!query) return list
                        return list.filter(p => p.terms.includes(query)).concat(matches)
                    }
                    onModelChanged: currentIndex = query ? 0 : manager.pageIndex
                    Connections {
                        target: manager
                        function onPageIndexChanged() { nav.currentIndex = manager.pageIndex }
                    }
                    delegate: QQ.AbstractButton {
                        id: entry
                        required property var modelData
                        readonly property bool chosen: nav.query ? ListView.isCurrentItem : manager.pageIndex === modelData.index
                        width: ListView.view.width
                        height: Math.min(49, Math.max(33, Math.floor((nav.height - 30) / 11)))
                        hoverEnabled: true
                        text: modelData.name
                        function open() {
                            const item = modelData
                            if (item.key !== undefined) manager.openGroup(item.key)
                            else manager.navigate(manager.pages[item.index][0])
                        }
                        onClicked: open()
                        background: RowPlane {
                            id: surface
                            hovered: entry.hovered
                            held: entry.down
                            focused: entry.visualFocus
                            selected: entry.chosen
                            bare: true
                        }
                        contentItem: RowLayout {
                            spacing: 9
                            Label {
                                Layout.leftMargin: 10
                                text: entry.modelData.key !== undefined ? "·" : String(entry.modelData.index).padStart(2, "0")
                                numeric: true
                                typeRole: "caption"
                                color: entry.chosen ? surface.ink : Lithic.fg3
                            }
                            Label {
                                Layout.fillWidth: true
                                text: entry.text
                                color: surface.ink
                                font.bold: entry.chosen
                            }
                        }
                    }
                }
            }
        }
        Rectangle { Layout.fillHeight: true; implicitWidth: 1; color: Lithic.vein }
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 0
            RowLayout {
                Layout.fillWidth: true
                Layout.margins: 24
                Layout.bottomMargin: 8
                spacing: 16
                Label { text: manager.pages[manager.pageIndex][1]; typeRole: "sentence" }
                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Lithic.vein }
                Label {
                    visible: manager.width >= 880
                    text: manager.snapshot ? manager.snapshot.processCount + " processes" : "Reading system…"
                    typeRole: "detail"
                    numeric: true
                }
            }
            Loader {
                id: stage
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumWidth: 0
                Layout.minimumHeight: 0
                onStatusChanged: if (status === Loader.Error) manager.notify("Could not load " + manager.pages[manager.pageIndex][1])
            }
        }
    }

    Instantiator {
        model: manager.pages.length
        delegate: Shortcut {
            required property int index
            sequence: "Alt+" + (index === 10 ? "A" : index)
            onActivated: manager.navigate(manager.pages[index][0])
        }
    }

    Dialog {
        id: question
        property var done
        property bool editing
        property string requiredText
        property string description
        function show(heading, message, action, edit, required, initial) {
            title = heading
            description = message
            done = action
            editing = edit
            requiredText = required
            input.text = initial
            open()
        }
        onOpened: if (input.visible) { input.forceActiveFocus(); input.selectAll() }
        actions: [{text:"Cancel"}, {text:editing ? "Save" : "Confirm", kind:editing ? "gold" : "danger",
                                    enabled:!requiredText || input.text === requiredText}]
        onActionTriggered: index => {
            if (index !== 1 || (requiredText && input.text !== requiredText)) return
            const action = done
            if (editing) action(input.text)
            else action()
        }
        ColumnLayout {
            width: parent.width
            spacing: 12
            BodyText { text: question.description; maximumLineCount: 10 }
            BodyText { visible: !!question.requiredText; text: "Type “" + question.requiredText + "” to confirm." }
            Field { id: input; visible: question.editing || !!question.requiredText }
        }
    }
    Slab {
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottomMargin: 22
        width: Math.min(manager.width - 48, 540)
        fill: Lithic.stone4
        visible: toastTimer.running
        Label { id: toastText; width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 5 }
        Timer { id: toastTimer; interval: 5500 }
        TapHandler { onTapped: toastTimer.stop() }
    }
}
