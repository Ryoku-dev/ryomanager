import QtQuick
import QtQuick.Layouts
import Lithic
import "Pages.js" as Pages

Window {
    id: manager
    visible: true
    title: "RyoManager"
    color: Lithic.ground
    width: Math.min(1380, Math.round(Screen.desktopAvailableWidth * 0.9))
    height: Math.min(860, Math.round(Screen.desktopAvailableHeight * 0.9))
    minimumWidth: 680
    minimumHeight: 540

    readonly property HubTone tone: HubTone {}
    readonly property bool showGloss: nativeBridge.showGloss
    readonly property bool wide: width >= 880
    property bool drawerOpen: false
    onWideChanged: drawerOpen = false
    property string version: ""
    readonly property var pages: Pages.pages
    readonly property var page: pages[pageIndex]
    readonly property int folderIndex: Pages.folders.findIndex(f => f.pages.includes(pageIndex))
    readonly property var outline: page.key === "storage" ? Pages.storage : stage.item?.outline || stage.item?.sectionItems || []
    readonly property int outlineIndex: {
        if (!outline.length) return -1
        if (stage.item?.sectionAt >= 0) return stage.item.sectionAt
        return Math.max(0, outline.findIndex(s => s.key === subpage))
    }
    readonly property Flickable scrollView: (stage.item as Flickable) || stage.item?.flickable || null
    readonly property real readProgress: scrollView && scrollView.contentHeight > scrollView.height
        ? (scrollView.contentY - scrollView.originY) / (scrollView.contentHeight - scrollView.height) : -1
    function chooseSection(index) {
        if (!outline[index]) return
        if (stage.item?.sectionItems?.length) {
            stage.item.jumpTo(index)
            focusPage()
        } else navigate(page.key + "/" + outline[index].key)
    }
    function focusPage() {
        drawerOpen = false
        stage.forceActiveFocus()
    }
    function focusSearch() {
        if (question.visible) return
        if (!wide) drawerOpen = true
        sidebar.search.forceActiveFocus()
        sidebar.search.selectAll()
    }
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
    onVisibilityChanged: if (manager.visibility !== Window.Minimized && manager.snapshot) manager.refresh()
    property bool collecting: false
    property string readingError: ""
    property int serial: 0
    property int generation: 0
    readonly property var pending: new Map()
    signal eventReceived(string name, var data)

    function call(name, args, done, failed) {
        const id = ++serial
        pending.set(id, {done, failed, owner: name === "Snapshot" || name === "Version" ? -1 : generation})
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
        // the address Ryoku Settings and older links have for it
        if (link === "storage/apps") link = "apps"
        const slash = link.indexOf("/")
        const key = slash < 0 ? link : link.slice(0, slash)
        const i = pages.findIndex(p => p.key === key)
        if (i < 0 || question.visible) return
        sidebar.search.clear()
        pendingInspection = null
        const section = slash < 0 ? "" : link.slice(slash + 1)
        const switching = i !== pageIndex || !stage.item
        if (switching) stage.source = ""
        if (switching || (key === "storage" && (subpage || "drives") !== (section || "drives"))) ++generation
        pageIndex = i
        subpage = section
        if (switching) stage.source = pages[i].view + ".qml"
        else if (scrollView && !section) scrollView.contentY = scrollView.originY
        sidebar.follow()
        focusPage()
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
            if (pendingInspection && page.key === "processes") {
                targetStart = pendingInspection.start
                targetPid = pendingInspection.pid
            }
            pendingInspection = null
            readingError = ""
        }, error => {
            collecting = false
            pendingInspection = null
            // a reading that keeps failing says so once, not every second
            if (error !== readingError) notify(error)
            readingError = error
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
        // the desktop's catalog, from the host; empty in English and absent under the tests
        if (typeof translations !== "undefined") {
            const table = JSON.parse(translations)
            Lithic.translator = s => table[s] || s
        }
        navigate(initialPage || "system")
        if (!stage.item) navigate("system")
        call("Version", [], result => version = result)
        refresh()
    }
    Timer {
        running: manager.visible && manager.visibility !== Window.Minimized
        interval: manager.interval
        repeat: true
        onTriggered: manager.refresh()
    }

    Shortcut { sequence: "Ctrl+K"; onActivated: manager.focusSearch() }
    Shortcut {
        sequence: "Ctrl+F"
        enabled: !["processes", "connections", "services", "apps"].includes(manager.page.key)
        onActivated: manager.focusSearch()
    }
    Shortcut { sequence: "Escape"; enabled: manager.drawerOpen; onActivated: manager.focusPage() }
    Shortcut { sequence: "Alt+Left"; onActivated: manager.navigate("system") }
    Shortcut { sequence: "Ctrl+Q"; onActivated: manager.close() }
    Shortcut { sequence: "F5"; onActivated: manager.refresh() }

    Rectangle {
        anchors.fill: parent
        color: manager.tone.side
    }
    CutRect {
        id: pane
        x: manager.wide ? sidebar.width : 8
        y: 8
        width: parent.width - x - 8
        height: parent.height - 16
        part: "pane"
        fill: manager.tone.pane
        lit: manager.tone.engraved
        strokeWidth: 1
        strokeColor: manager.tone.paneStroke

        RegSheet { visible: manager.tone.engraved; anchors.fill: parent }
        Masthead { id: masthead; width: parent.width }
        Label {
            id: pageHeading
            visible: !masthead.hero
            x: 24
            y: masthead.height + 4
            width: parent.width - 48
            text: Lithic.tr(manager.page.name) + (manager.page.key === "storage" ? "  /  " + Lithic.tr(manager.outline[manager.outlineIndex]?.name) : "")
            typeRole: "sentence"
            font.pixelSize: manager.tone.engraved ? 32 : token.pixelSize
            lineHeight: manager.tone.engraved ? 40 : token.lineHeight
        }
        Loader {
            id: stage
            objectName: "stage"
            enabled: !manager.drawerOpen
            y: pageHeading.visible ? pageHeading.y + pageHeading.height + 4 : masthead.height
            width: parent.width
            height: parent.height - y - 8
            onStatusChanged: if (status === Loader.Error) manager.notify(Lithic.tr("Could not load %1").arg(Lithic.tr(manager.page.name)))
            onLoaded: arrival.play()
            transform: Translate { id: stageShift }
            transformOrigin: Item.Top
        }
        // A page arrives in its style's own way (the desktop's motion pages): Lithic fades in
        // over 240 and rises into place on its big spring, Material fades through from 0.92 over
        // 210, Fluent rises from 140 below over 300 on its settle curve, Adwaita changes at once.
        // Only the stage moves; the sidebar and the frame stay still. Reduced motion skips it.
        ParallelAnimation {
            id: arrival
            readonly property string style: Lithic.style.id
            readonly property int span: Lithic.duration(style === "material" ? 210 : style === "fluent" ? 300 : 240)
            function play() {
                stop()
                if (Lithic.reduceMotion || style === "adwaita") return
                stage.opacity = 0
                stageShift.y = style === "lithic" ? Lithic.style.size.workPaneRise : style === "fluent" ? 140 : 0
                stage.scale = style === "material" ? 0.92 : 1
                start()
            }
            onStopped: { stage.opacity = 1; stageShift.y = 0; stage.scale = 1 }
            NumberAnimation {
                target: stage; property: "opacity"; to: 1; duration: arrival.span
                easing.type: arrival.style === "material" ? Easing.Linear : Easing.OutCubic
            }
            // Fluent's settle curve, 0.1, 0.9, 0.2, 1
            NumberAnimation {
                target: stageShift; property: "y"; to: 0; duration: Lithic.duration(arrival.style === "lithic" ? Lithic.style.motion.spatial : 300)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: arrival.style === "lithic" ? Lithic.curveMove : [0.1, 0.9, 0.2, 1, 1, 1]
            }
            NumberAnimation {
                target: stage; property: "scale"; to: 1; duration: arrival.span
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Lithic.curve
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        // the round designs dim the window with the style's scrim under the modal sidebar
        color: manager.tone.engraved ? Lithic.alpha(Lithic.ground, 0.7) : Lithic.scrim
        visible: manager.drawerOpen
        MouseArea { anchors.fill: parent; onClicked: manager.focusPage() }
    }
    Sidebar {
        id: sidebar
        objectName: "sidebar"
        width: 272
        height: parent.height
        visible: manager.wide || manager.drawerOpen
        onVisibleChanged: if (visible) follow()
    }

    Instantiator {
        model: manager.pages.length
        delegate: Shortcut {
            required property int index
            sequence: "Alt+" + (index === 10 ? "A" : index === 11 ? "I" : index)
            onActivated: manager.navigate(manager.pages[index].key)
        }
    }

    Dialog {
        id: question
        objectName: "confirmation"
        property var callback
        property bool editing
        property string requiredText
        property string description
        function show(heading, message, action, edit, required, initial) {
            question.title = heading
            question.description = message
            question.callback = action
            question.editing = edit
            question.requiredText = required
            input.text = initial
            open()
        }
        onClosed: question.callback = null
        onOpened: if (input.visible) { input.forceActiveFocus(); input.selectAll() }
        actions: [{text:Lithic.tr("Cancel")}, {text:editing ? Lithic.tr("Save") : Lithic.tr("Confirm"), kind:editing ? "gold" : "danger",
                                    enabled:!requiredText || input.text === requiredText}]
        onActionTriggered: index => {
            if (index !== 1 || (requiredText && input.text !== requiredText)) return
            const action = question.callback
            if (editing) action(input.text)
            else action()
        }
        ColumnLayout {
            width: parent.width
            spacing: 12
            BodyText { text: question.description; maximumLineCount: 10 }
            BodyText { visible: !!question.requiredText; text: Lithic.tr("Type “%1” to confirm.").arg(question.requiredText) }
            Field { id: input; visible: question.editing || !!question.requiredText }
        }
    }
    // Material draws the notice as its snackbar: inverse surface, corner 4, 12 from the window,
    // growing from 0.8 as it fades in. It keeps five lines, not Material's two, so a long backend
    // error still reads whole
    Slab {
        id: notice
        readonly property bool snackbar: Lithic.style.id === "material"
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: pane.horizontalCenter
        anchors.bottomMargin: snackbar ? 12 : 22
        width: Math.min(pane.width - 48, 540)
        fill: snackbar ? Lithic.paint("snackbar") : Lithic.stone4
        inset: snackbar ? Lithic.style.size.placardInset : Lithic.style.size.slabInset
        Binding on cut { when: notice.snackbar; value: Lithic.style.corner.snackbar }
        opacity: toastTimer.running ? 1 : 0
        scale: toastTimer.running || !snackbar ? 1 : 0.8
        visible: opacity > 0
        ChiselNumberBehavior on opacity { enabled: notice.snackbar; duration: Lithic.style.motion.effects }
        ChiselNumberBehavior on scale { enabled: notice.snackbar; duration: Lithic.style.motion.spatialFast }
        Label {
            id: toastText
            width: parent.width
            wrapMode: Text.Wrap
            maximumLineCount: 5
            ink: notice.snackbar ? Lithic.paint("snackbarInk") : Lithic.fg
        }
        Timer { id: toastTimer; interval: 5500 }
        // takes the tap itself: a passive tap also pressed the row or button under the notice
        TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: toastTimer.stop() }
    }
}
