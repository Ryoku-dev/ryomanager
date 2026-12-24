import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import QtCore
import Lithic
import "Format.js" as F

PageView {
    id: page
    readonly property var periods: ["15m", "1h", "6h", "24h", "3d", "7d", "30d"]
    readonly property var minutes: [15, 60, 360, 1440, 4320, 10080, 43200]
    readonly property var metrics: ["cpu", "memory", "disk", "network", "gpu", "temperature", "battery", "processes"]
    readonly property var labels: ["CPU", Lithic.tr("Memory"), Lithic.tr("Disk"), Lithic.tr("Network"), "GPU", Lithic.tr("Temperature"), Lithic.tr("Battery"), Lithic.tr("Processes")]
    property int periodIndex: 1
    property int metricIndex: 0
    readonly property string period: periods[periodIndex]
    readonly property string metric: metrics[metricIndex]
    readonly property real duration: minutes[periodIndex] * 60000
    property real endMs: 0
    property real selected: 0
    property var timeline: null
    property var frame: null
    property string loadError: ""
    property string frameError: ""
    property string extra: ""
    property bool busy: false
    property int generation: 0
    property int sortIndex: 0
    readonly property var points: timeline?.points || []
    readonly property real timestamp: selected || points[points.length - 1]?.time || 0
    readonly property var tasks: {
        const key = metrics[sortIndex]
        return (frame?.tasks || []).slice().sort((a, b) => (b[key] ?? -1) - (a[key] ?? -1))
    }
    readonly property var events: {
        const term = filter.text.trim().toLowerCase()
        return (timeline?.events || []).filter(e => eventText(e).toLowerCase().includes(term))
    }

    // The recorder stores its events in English; they are translated as they are shown.
    readonly property var fixedEvents: ({
        "Recording started": Lithic.tr("Recording started"),
        "Power source changed to ac": Lithic.tr("Power source changed to ac"),
        "Power source changed to battery": Lithic.tr("Power source changed to battery"),
        "Power source changed to unknown": Lithic.tr("Power source changed to unknown"),
        "CPU usage reached 85%": Lithic.tr("CPU usage reached 85%"),
        "Memory usage reached 90%": Lithic.tr("Memory usage reached 90%"),
        "GPU usage reached 90%": Lithic.tr("GPU usage reached 90%"),
        "Network traffic reached 50 MiB/s": Lithic.tr("Network traffic reached 50 MiB/s"),
        "Disk activity reached 90%": Lithic.tr("Disk activity reached 90%"),
        "A sensor reached 90 °C": Lithic.tr("A sensor reached 90 °C"),
        "Battery at or below 15%": Lithic.tr("Battery at or below 15%")
    })
    function eventText(e) {
        if (e.kind === "start") return Lithic.tr("%1 started").arg(e.label.replace(/ started$/, ""))
        if (e.kind === "exit") return Lithic.tr("%1 exited").arg(e.label.replace(/ exited$/, ""))
        if (e.kind === "gap") return Lithic.tr("No readings for %1").arg(e.label.replace(/^No readings for /, ""))
        return fixedEvents[e.label] || e.label
    }
    function stamp(ms) { return Qt.formatDateTime(new Date(ms), "MMM d, hh:mm:ss") }
    function format(key, value) {
        if (value == null) return Lithic.tr("Unavailable")
        if (key === "processes") return F.number(value)
        if (key === "temperature") return value.toFixed(1) + " °C"
        if (key === "disk" || key === "network") return F.rate(value)
        return F.percent(value)
    }
    function load() {
        refresh.stop()
        const ticket = ++generation
        manager.call("History", [period, metric, endMs], report => {
            if (ticket !== generation) return
            timeline = report
            loadError = ""
            if (!points.length || selected < points[0].time || selected > points[points.length - 1].time)
                selected = 0
            if (!endMs) refresh.start()
        }, message => {
            if (ticket !== generation) return
            loadError = message
            if (!endMs) refresh.start()
        })
    }
    function range(index, end = 0, peak = 0) {
        timeline = null
        selected = peak
        endMs = end
        periodIndex = index
        load()
    }
    function inspect() {
        const time = timestamp
        if (!time) return
        manager.call("InspectFrame", [time], result => {
            if (time === timestamp) {
                frameError = ""
                frame = result
            }
        }, message => { if (time === timestamp) frameError = message })
    }
    function updateRecord(clear) {
        busy = true
        manager.call(clear ? "ClearHistory" : "RecordHistory", clear ? [] : [!timeline.recording], () => {
            busy = false
            if (clear) {
                extra = ""
                range(periodIndex)
            } else load()
        }, message => {
            busy = false
            manager.notify(message)
        })
    }
    function exportCSV(url) {
        const path = manager.localPath(url)
        if (!path) {
            manager.notify(Lithic.tr("Choose a local file for the CSV export."))
            return
        }
        busy = true
        manager.call("ExportHistory", [period, endMs, path], message => {
            busy = false
            manager.notify(message)
        }, message => {
            busy = false
            manager.notify(message)
        })
    }

    Component.onCompleted: load()
    Timer {
        id: refresh
        interval: page.timeline?.recording && !page.points.length ? 1500 : 10000
        onTriggered: page.load()
    }
    // Coalesce drag events rather than querying the database on every pixel.
    onTimestampChanged: {
        frame = null
        frameError = ""
        query.restart()
    }
    Timer { id: query; interval: 55; onTriggered: page.inspect() }
    FileDialog {
        id: save
        title: Lithic.tr("Save resource readings")
        fileMode: FileDialog.SaveFile
        nameFilters: [Lithic.tr("CSV files (*.csv)")]
        defaultSuffix: "csv"
        onAccepted: page.exportCSV(selectedFile)
    }

    sectionItems: [
        {name: resourceHeading.text, item: resourceHeading},
        {name: processHeading.text, item: processHeading},
        {name: eventHeading.text, item: eventHeading},
        {name: savedHeading.text, item: savedHeading}
    ].filter(entry => entry.item.visible)
    readonly property int visibleSections: sectionItems.length
    readonly property int viewIndex: extra === "map" ? 1 : extra === "power" ? 2 : 0

    RowLayout {
        Layout.fillWidth: true
        spacing: LithicTokens.space.s3
        BodyText {
            typeRole: "proof"
            muted: true
            text: !page.timeline ? Lithic.tr("Reading history…") : page.timeline.recording
                ? Lithic.tr("Recording every 15 seconds while open · Saved locally for 30 days")
                : Lithic.tr("Recording paused · Saved locally for 30 days")
        }
        Plaque {
            kind: "quiet"
            small: true
            glyph: page.timeline?.recording ? "pause" : "play_arrow"
            text: page.timeline?.recording ? Lithic.tr("Pause") : Lithic.tr("Resume")
            accessibleName: page.timeline?.recording ? Lithic.tr("Pause recording") : Lithic.tr("Resume recording")
            enabled: !page.busy && !!page.timeline
            onClicked: page.updateRecord(false)
        }
    }
    SectionTitle {
        id: resourceHeading
        text: page.extra === "power" ? Lithic.tr("Time powered on") : page.extra === "map" ? Lithic.tr("Hourly peaks") : Lithic.tr("Resource history")
        index: 1
        total: page.visibleSections
    }
    GridLayout {
        Layout.fillWidth: true
        columns: width >= viewMode.implicitWidth + metricChoice.implicitWidth + columnSpacing ? 2 : 1
        columnSpacing: LithicTokens.space.s3
        rowSpacing: LithicTokens.space.s2
        Segmented {
            id: viewMode
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            accessibleName: Lithic.tr("History view")
            model: [Lithic.tr("Timeline"), Lithic.tr("Hourly map"), Lithic.tr("Power-on time")]
            Binding on currentIndex { value: page.viewIndex }
            onActivated: index => page.extra = ["", "map", "power"][index]
        }
        Choice {
            id: metricChoice
            visible: page.extra !== "power"
            Layout.alignment: Qt.AlignRight
            Layout.fillWidth: parent.columns === 1
            Accessible.name: Lithic.tr("Resource")
            options: page.labels
            currentIndex: page.metricIndex
            onSelected: index => {
                page.metricIndex = index
                page.range(page.periodIndex, page.endMs)
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        visible: !!page.loadError || !!page.frameError
        BodyText { color: Lithic.amber; text: page.loadError || page.frameError }
        Action { text: Lithic.tr("Retry"); onClicked: page.loadError ? page.load() : page.inspect() }
    }
    Loader {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 1
        visible: !!item
        sourceComponent: page.extra === "map" ? hourly : page.extra === "power" ? activity : null
    }
    Component {
        id: hourly
        HistoryHourly {
            metric: page.metric
            label: page.labels[page.metricIndex]
            formatValue: page.format
            onInspect: (time, until) => {
                page.range(page.periods.indexOf("1h"), until, time)
                page.extra = ""
                page.contentY = 0
            }
        }
    }
    Component {
        id: activity
        Panel {
            id: days
            property var report: null
            property string errorMessage: ""
            Component.onCompleted: manager.call("Activity", [], r => report = r, message => errorMessage = message)
            function inspectDay(date) {
                const end = new Date(date + "T00:00:00")
                end.setDate(end.getDate() + 1)
                page.range(page.periods.indexOf("24h"), end.getTime() > Date.now() ? 0 : end.getTime() - 1)
                page.extra = ""
                page.contentY = 0
            }
            Waiting { Layout.fillWidth: true; active: !days.report && !days.errorMessage; text: Lithic.tr("Reading the system journal…") }
            BodyText {
                visible: !!days.report || !!days.errorMessage
                muted: true
                text: days.errorMessage || (!days.report ? ""
                    : !days.report.days.length ? Lithic.tr("No daily activity is available in the system journal.")
                    : Lithic.tr("Hours awake, excluding sleep · Journal since %1 · %2 boots. Choose a day to inspect its readings.")
                        .arg(days.report.since).arg(days.report.boots))
            }
            GridLayout {
                Layout.fillWidth: true
                columns: page.width > 720 ? 2 : 1
                uniformCellWidths: true
                columnSpacing: LithicTokens.space.s5
                Repeater {
                    model: days.report?.days || []
                    RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Plaque {
                            kind: "quiet"
                            small: true
                            text: Qt.formatDateTime(new Date(modelData.date + "T12:00:00"), "MMM d")
                            onClicked: days.inspectDay(modelData.date)
                        }
                        Blade {
                            Layout.fillWidth: true
                            fraction: Math.min(1, modelData.hours / 24)
                            fill: Lithic.goldInk
                        }
                        Label { numeric: true; text: modelData.hours.toFixed(1) + " h" }
                    }
                }
            }
        }
    }
    Panel {
        visible: !page.extra
        RowLayout {
            Layout.fillWidth: true
            spacing: LithicTokens.space.s2
            Choice {
                Accessible.name: Lithic.tr("History range")
                options: [Lithic.tr("15 minutes"), Lithic.tr("1 hour"), Lithic.tr("6 hours"), Lithic.tr("24 hours"), Lithic.tr("3 days"), Lithic.tr("7 days"), Lithic.tr("30 days")]
                currentIndex: page.periodIndex
                onSelected: index => page.range(index)
            }
            Item { Layout.fillWidth: true }
            IconPlaque {
                small: true
                kind: "quiet"
                glyph: "chevron_left"
                accessibleName: Lithic.tr("Previous period")
                enabled: (page.endMs || Date.now()) - page.duration > Date.now() - 30 * 86400000
                onClicked: page.range(page.periodIndex, (page.endMs || Date.now()) - page.duration)
            }
            Plaque {
                kind: "quiet"
                small: true
                text: Lithic.tr("Latest")
                enabled: !!page.endMs || !!page.selected
                onClicked: page.range(page.periodIndex)
            }
            IconPlaque {
                small: true
                kind: "quiet"
                glyph: "chevron_right"
                accessibleName: Lithic.tr("Next period")
                enabled: !!page.endMs
                onClicked: {
                    const end = page.endMs + page.duration
                    page.range(page.periodIndex, end >= Date.now() - 15000 ? 0 : end)
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            visible: !!page.points.length
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Lithic.style.size.settingsDetailGap
                BodyText { text: page.labels[page.metricIndex]; typeRole: "row" }
                BodyText { muted: true; typeRole: "detail"; text: page.stamp(page.timestamp); numeric: true }
            }
            Label {
                typeRole: "sentence"
                numeric: true
                text: page.frame ? page.format(page.metric, page.frame.reading[page.metric]) : "…"
            }
        }
        HistoryPlot {
            id: graph
            visible: !!page.points.length
            points: page.points
            metric: page.metric
            selected: page.timestamp
            duration: page.duration
            onSeek: timestamp => page.selected = timestamp
        }
        RowLayout {
            visible: graph.available
            Layout.fillWidth: true
            BodyText { muted: true; typeRole: "detail"; numeric: true; text: page.stamp(graph.first) }
            BodyText {
                visible: graph.first !== graph.last
                muted: true
                typeRole: "detail"
                numeric: true
                horizontalAlignment: Text.AlignRight
                text: page.stamp(graph.last)
            }
        }
        GridLayout {
            visible: !!page.points.length
            Layout.fillWidth: true
            columns: width >= 610 ? 4 : 2
            uniformCellWidths: true
            columnSpacing: LithicTokens.space.s4
            rowSpacing: LithicTokens.space.s3
            Repeater {
                model: page.metrics.length
                ColumnLayout {
                    required property int index
                    readonly property string key: page.metrics[index]
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    spacing: Lithic.style.size.settingsDetailGap
                    BodyText { text: page.labels[index]; muted: true; typeRole: "detail" }
                    BodyText {
                        typeRole: "row"
                        numeric: true
                        ink: page.metric === key ? Lithic.goldInk : Lithic.fg
                        text: page.frame ? page.format(key, page.frame.reading[key]) : "—"
                    }
                }
            }
        }
        BodyText {
            visible: !page.points.length
            muted: true
            text: !page.timeline ? Lithic.tr("Reading history…") : page.timeline.recording && !page.endMs
                ? Lithic.tr("Waiting for the first reading…") : Lithic.tr("No readings in this period.")
        }
        BodyText {
            muted: true
            typeRole: "detail"
            visible: !!page.endMs
            text: Lithic.tr("Until %1").arg(page.stamp(page.endMs))
        }
    }

    SectionTitle { id: processHeading; text: Lithic.tr("Busiest processes"); index: 2; total: page.visibleSections; visible: !!page.points.length }
    Panel {
        visible: !!page.points.length
        RowLayout {
            Layout.fillWidth: true
            BodyText { typeRole: "detail"; muted: true; text: Lithic.tr("Highest first · %1").arg(page.stamp(page.timestamp)) }
            Choice {
                Accessible.name: Lithic.tr("Sort processes by")
                options: ["CPU", Lithic.tr("Memory"), Lithic.tr("Disk")]
                currentIndex: page.sortIndex
                onSelected: index => page.sortIndex = index
            }
        }
        Column {
            Layout.fillWidth: true
            Repeater {
                model: page.tasks
                SettingRow {
                    required property int index
                    required property var modelData
                    width: parent.width
                    first: index === 0
                    title: modelData.name + " · PID " + modelData.pid
                    detail: ["CPU " + F.percent(modelData.cpu), Lithic.tr("Memory %1").arg(F.bytes(modelData.memory)),
                             Lithic.tr("Disk %1").arg(modelData.disk == null ? "—" : F.rate(modelData.disk))]
                            .filter((value, i) => i !== page.sortIndex).join(" · ")
                    Label {
                        typeRole: "row"
                        numeric: true
                        text: [F.percent(modelData.cpu), F.bytes(modelData.memory),
                               modelData.disk == null ? "—" : F.rate(modelData.disk)][page.sortIndex]
                    }
                }
            }
        }
        Waiting { Layout.fillWidth: true; active: !page.tasks.length && !page.frame && !page.frameError; text: Lithic.tr("Reading sample…") }
        BodyText {
            visible: !page.tasks.length && (!!page.frame || !!page.frameError)
            muted: true
            text: page.frame ? Lithic.tr("No saved processes for this time.") : page.frameError
        }
    }
    SectionTitle { id: eventHeading; text: Lithic.tr("Events"); index: 3; total: page.visibleSections; visible: !!page.points.length }
    Panel {
        visible: !!page.points.length
        rows: true
        spacingInside: LithicTokens.space.s2
        Field { id: filter; placeholderText: Lithic.tr("Search recent events") }
        ListView {
            id: eventList
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 370)
            visible: count > 0
            clip: true
            spacing: Lithic.style.look.engraved ? 0 : Lithic.style.size.settingsRowGap
            model: page.events.length
            reuseItems: true
            // declared in the list it went into its moving content, where it found no flickable
            ScrollRail {
                parent: eventList
                anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
                flickable: eventList
            }
            delegate: DataRow {
                required property int index
                readonly property var entry: page.events[index]
                width: ListView.view.width - LithicTokens.space.s3
                first: index === 0
                last: index === page.events.length - 1
                title: !entry ? "" : (entry.kind === "warning" ? Lithic.tr("Warning · %1").arg(page.eventText(entry)) : page.eventText(entry))
                detail: entry ? page.stamp(entry.time) : ""
                value: entry?.time === page.timestamp ? Lithic.tr("Selected") : ""
                interactive: true
                onClicked: {
                    if (!entry) return
                    page.extra = ""
                    page.selected = entry.time
                    page.contentY = 0
                }
            }
        }
        BodyText { visible: !page.events.length; muted: true; text: Lithic.tr("No matching events.") }
    }

    SectionTitle { id: savedHeading; text: Lithic.tr("Saved readings"); index: page.visibleSections; total: page.visibleSections }
    Panel {
        Column {
            Layout.fillWidth: true
            SettingRow {
                width: parent.width
                first: true
                title: Lithic.tr("Export readings")
                detail: Lithic.tr("Save all resources in the selected period.")
                Plaque {
                    kind: "quiet"
                    small: true
                    glyph: "download"
                    text: Lithic.tr("Export CSV")
                    enabled: !page.busy && !!page.points.length
                    onClicked: {
                        const location = StandardPaths.writableLocation(StandardPaths.DocumentsLocation)
                        save.selectedFile = location + "/ryomanager-" +
                            Qt.formatDateTime(new Date(page.endMs || Date.now()), "yyyy-MM-dd-hhmmss") + ".csv"
                        save.open()
                    }
                }
            }
            SettingRow {
                width: parent.width
                title: Lithic.tr("Clear history")
                detail: Lithic.tr("Remove readings, process names and events for all dates.")
                Plaque {
                    kind: "dangerLine"
                    small: true
                    glyph: "delete"
                    text: Lithic.tr("Clear history")
                    enabled: !page.busy && !!page.timeline
                    onClicked: manager.confirm(Lithic.tr("Clear all history?"),
                        Lithic.tr("This permanently removes saved readings, process names and events for all dates. Your recording preference stays the same."),
                        () => page.updateRecord(true))
                }
            }
        }
    }
}
