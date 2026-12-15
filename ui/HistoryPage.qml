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
    readonly property var labels: ["CPU", "Memory", "Disk", "Network", "GPU", "Temperature", "Battery", "Processes"]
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
        return (timeline?.events || []).filter(e => e.label.toLowerCase().includes(term))
    }

    function stamp(ms) { return Qt.formatDateTime(new Date(ms), "MMM d, hh:mm:ss") }
    function format(key, value) {
        if (value == null) return "Unavailable"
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
            manager.notify("Choose a local file for the CSV export.")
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
        title: "Save resource readings"
        fileMode: FileDialog.SaveFile
        nameFilters: ["CSV files (*.csv)"]
        defaultSuffix: "csv"
        onAccepted: page.exportCSV(selectedFile)
    }

    Flow {
        Layout.fillWidth: true
        spacing: 8
        Choice {
            Accessible.name: "Resource"
            options: page.labels
            currentIndex: page.metricIndex
            onSelected: index => {
                page.metricIndex = index
                page.range(page.periodIndex, page.endMs)
            }
        }
        Choice {
            Accessible.name: "History range"
            options: ["15 minutes", "1 hour", "6 hours", "24 hours", "3 days", "7 days", "30 days"]
            currentIndex: page.periodIndex
            onSelected: index => page.range(index)
        }
        Action {
            text: "← Earlier"
            enabled: (page.endMs || Date.now()) - page.duration > Date.now() - 30 * 86400000
            onClicked: page.range(page.periodIndex, (page.endMs || Date.now()) - page.duration)
        }
        Action {
            text: "Later →"
            enabled: !!page.endMs
            onClicked: {
                const end = page.endMs + page.duration
                page.range(page.periodIndex, end >= Date.now() - 15000 ? 0 : end)
            }
        }
        Action { text: "Latest"; enabled: !!page.endMs || !!page.selected; onClicked: page.range(page.periodIndex) }
        Action { text: "Hourly map"; primary: page.extra === "map"; onClicked: page.extra = primary ? "" : "map" }
        Action { text: "Power-on time"; primary: page.extra === "power"; onClicked: page.extra = primary ? "" : "power" }
    }
    BodyText {
        muted: true
        text: (page.timeline ? (page.timeline.recording ? "Recording" : "Paused") : "Reading history…")
            + " · Every 15 s while open · Saved locally for 30 days" + (page.endMs ? " · Until " + page.stamp(page.endMs) : "")
    }
    RowLayout {
        Layout.fillWidth: true
        visible: !!page.loadError || !!page.frameError
        BodyText { color: Lithic.amber; text: page.loadError || page.frameError }
        Action { text: "Retry"; onClicked: page.loadError ? page.load() : page.inspect() }
    }
    Loader {
        Layout.fillWidth: true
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
            }
        }
    }
    Component {
        id: activity
        Panel {
            id: days
            property var report: null
            property string errorMessage: ""
            title: "Time powered on"
            Component.onCompleted: manager.call("Activity", [], r => report = r, message => errorMessage = message)
            function inspectDay(date) {
                const end = new Date(date + "T00:00:00")
                end.setDate(end.getDate() + 1)
                page.range(page.periods.indexOf("24h"), end.getTime() > Date.now() ? 0 : end.getTime() - 1)
                page.extra = ""
            }
            BodyText {
                muted: true
                text: days.errorMessage || (!days.report ? "Reading the system journal…"
                    : !days.report.days.length ? "No daily activity is available in the system journal."
                    : "Hours awake, excluding sleep · Journal since " + days.report.since + " · " + days.report.boots
                        + " boots. Choose a day to inspect its readings.")
            }
            GridLayout {
                Layout.fillWidth: true
                columns: width > 620 ? 2 : 1
                uniformCellWidths: true
                columnSpacing: 24
                Repeater {
                    model: days.report?.days || []
                    RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        Action {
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
        visible: !!page.points.length
        title: page.labels[page.metricIndex] + " · " + (page.frame
               ? page.format(page.metric, page.frame.reading[page.metric]) : "…") + " · " + page.stamp(page.timestamp)
        HistoryPlot {
            id: graph
            points: page.points
            metric: page.metric
            selected: page.timestamp
            duration: page.duration
            onSeek: timestamp => page.selected = timestamp
        }
        RowLayout {
            visible: graph.available
            Layout.fillWidth: true
            BodyText { muted: true; text: page.stamp(graph.first) }
            BodyText {
                visible: graph.first !== graph.last
                muted: true
                horizontalAlignment: Text.AlignRight
                text: page.stamp(graph.last)
            }
        }
        BodyText {
            muted: true
            text: page.frame ? page.metrics.map((key, i) => {
                const value = page.frame.reading[key]
                return value == null ? "" : page.labels[i] + " " + page.format(key, value)
            }).filter(Boolean).join("   ·   ") : ""
        }
    }
    BodyText {
        visible: !!page.timeline && !page.points.length
        text: page.timeline?.recording && !page.endMs ? "Waiting for the first reading…" : "No readings in this period."
    }
    Flow {
        Layout.fillWidth: true
        spacing: 8
        Action {
            text: page.timeline?.recording ? "Pause recording" : "Resume recording"
            enabled: !page.busy && !!page.timeline
            onClicked: page.updateRecord(false)
        }
        Action {
            text: "Export CSV"
            enabled: !page.busy && !!page.points.length
            onClicked: {
                const location = StandardPaths.writableLocation(StandardPaths.DocumentsLocation)
                save.selectedFile = location + "/ryomanager-" +
                    Qt.formatDateTime(new Date(page.endMs || Date.now()), "yyyy-MM-dd-hhmmss") + ".csv"
                save.open()
            }
        }
        Action {
            text: "Clear history"
            enabled: !page.busy && !!page.timeline
            danger: true
            onClicked: manager.confirm("Clear all history?",
                "This permanently removes saved readings, process names and events for all dates. Your recording preference stays the same.",
                () => page.updateRecord(true))
        }
    }
    GridLayout {
        Layout.fillWidth: true
        visible: !!page.points.length
        columns: width >= 760 ? 2 : 1
        uniformCellWidths: true
        columnSpacing: 14
        rowSpacing: 14
        Panel {
            title: "Busiest processes"
            Layout.alignment: Qt.AlignTop
            Layout.preferredWidth: 1
            RowLayout {
                Layout.fillWidth: true
                BodyText { muted: true; text: "Highest first" }
                Choice {
                    Accessible.name: "Sort processes by"
                    options: ["CPU", "Memory", "Disk"]
                    currentIndex: page.sortIndex
                    onSelected: index => page.sortIndex = index
                }
            }
            Repeater {
                model: page.tasks
                DataRow {
                    required property var modelData
                    title: modelData.name + " · PID " + modelData.pid
                    detail: "CPU " + F.percent(modelData.cpu) + " · Memory " + F.bytes(modelData.memory)
                          + " · Disk " + (modelData.disk == null ? "—" : F.rate(modelData.disk))
                }
            }
            BodyText {
                visible: !page.tasks.length
                muted: true
                text: page.frame ? "No saved processes for this time." : page.frameError || "Reading sample…"
            }
        }
        Panel {
            title: "Events"
            Layout.alignment: Qt.AlignTop
            Layout.preferredWidth: 1
            Field { id: filter; placeholderText: "Search recent events" }
            ListView {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(contentHeight, 490)
                visible: count > 0
                clip: true
                model: page.events.length
                reuseItems: true
                ScrollRail {
                    anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
                    flickable: parent
                }
                delegate: DataRow {
                    required property int index
                    readonly property var entry: page.events[index]
                    width: ListView.view.width - 12
                    title: (entry?.kind === "warning" ? "Warning · " : "") + (entry?.label || "")
                    detail: entry ? page.stamp(entry.time) : ""
                    value: entry?.time === page.timestamp ? "Selected" : ""
                    interactive: true
                    onClicked: if (entry) page.selected = entry.time
                }
            }
            BodyText { visible: !page.events.length; muted: true; text: "No matching events." }
        }
    }
}
