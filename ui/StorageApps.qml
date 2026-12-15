import QtQuick
import QtQuick.Layouts
import Lithic
import "Format.js" as F

ColumnLayout {
    id: root

    property var inventory: null
    property var usage: ({})
    property double cacheBytes: 0
    property var job: null
    property bool busy: false
    property bool measuring: false
    property int generation: 0
    property bool changing: false
    property string source: ""
    property string expanded: ""
    readonly property var apps: inventory?.apps || []
    readonly property var sources: {
        const names = []
        for (const app of apps) {
            if (!names.includes(app.source)) names.push(app.source)
        }
        return ["All sources", "Updates"].concat(names.sort())
    }
    readonly property var matching: {
        const needle = search.text.trim().toLowerCase()
        return apps.filter(app => (!source || source === app.source || (source === "Updates" && app.update))
            && (app.name + " " + app.package).toLowerCase().includes(needle))
            .sort((a, b) => total(b) - total(a) || a.name.localeCompare(b.name))
    }

    function total(app) {
        const use = usage[app.key]
        return app.bytes + (use?.data || 0) + (use?.cache || 0)
    }

    function failed(error) {
        busy = changing = false
        manager.notify(error)
    }

    function refresh() {
        if (busy) return
        busy = true
        manager.call("Applications", [], result => {
            inventory = result
            busy = false
            measuring = true
            const sequence = ++generation
            if (!sources.includes(source)) source = ""
            // Browsing and searching are available before measuring home folders finishes.
            manager.call("AppData", [], data => {
                if (sequence !== generation) return
                const byKey = {}
                let sum = 0
                for (const entry of data || []) {
                    byKey[entry.key] = entry
                    sum += entry.cache
                }
                usage = byKey
                cacheBytes = sum
                measuring = false
            }, error => {
                if (sequence !== generation) return
                measuring = false
                manager.notify(error)
            })
        }, failed)
    }

    function change(app, clear) {
        if (changing || job) return
        changing = true
        manager.call(clear ? "ClearAppCache" : "ChangeApp", clear ? [app.key] : [app.key, "remove"], () => {
            changing = false
            manager.notify(clear ? app.name + " has an empty cache." : app.name + " is removed. Your settings and files stay.")
            refresh()
        }, error => {
            failed(error)
            refresh()
        })
    }

    function remove(app) {
        changing = true
        manager.call("AppNeeds", [app.key], needs => {
            changing = false
            if (needs?.length) {
                manager.notify(needs.join(", ") + (needs.length === 1 ? " needs " : " need ") + app.name + ". Remove the dependent apps first.")
                return
            }
            manager.confirm("Remove " + app.name + "?",
                "This uninstalls " + app.name + " for everyone on this computer. Your settings and files stay.",
                () => change(app, false))
        }, failed)
    }

    Component.onCompleted: {
        refresh()
        manager.call("AppJob", [], running => job = running)
    }

    Connections {
        target: manager
        function onEventReceived(name, data) {
            if (name !== "app-job") return
            root.job = data
            // A change started before this page opened has no local completion callback.
            if (!data && !root.changing) root.refresh()
        }
    }

    spacing: 12
    RowLayout {
        Layout.topMargin: 16
        Layout.leftMargin: 24
        Layout.rightMargin: 24
        BodyText {
            muted: true
            text: root.inventory ? F.number(root.inventory.count) + " installed · " + F.bytes(root.inventory.total)
                + (root.cacheBytes ? " · " + F.bytes(root.cacheBytes) + " cache" : "")
                : root.busy ? "Reading installed apps…" : "Could not read installed apps."
        }
        Action { text: "Refresh"; enabled: !root.busy && !root.measuring && !root.job && !root.changing; onClicked: root.refresh() }
    }

    RowLayout {
        visible: !!root.job
        Layout.leftMargin: 24
        Layout.rightMargin: 24
        BodyText {
            text: root.job ? ({"remove": "Removing ", "install": "Installing ", "update": "Updating "}[root.job.verb] || "")
                + root.job.name + " · " + (root.job.step || "Waiting for the package manager…") : ""
        }
        Action { text: "Cancel"; onClicked: manager.call("CancelAppChange", []) }
    }
    BladeProgress {
        Layout.fillWidth: true
        Layout.leftMargin: 24
        Layout.rightMargin: 24
        visible: root.busy || root.measuring || !!root.job
        active: visible
        indeterminate: !root.job?.total
        value: root.job?.total ? root.job.done / root.job.total : 0
    }

    RowLayout {
        visible: !!root.inventory
        Layout.leftMargin: 24
        Layout.rightMargin: 24
        Field { id: search; placeholderText: "Search by app or package" }
        Choice {
            options: root.sources
            Accessible.name: "Filter apps by source"
            Binding on currentIndex { value: Math.max(0, root.sources.indexOf(root.source)) }
            onSelected: index => root.source = index ? root.sources[index] : ""
        }
    }
    BodyText {
        Layout.leftMargin: 24
        Layout.rightMargin: 24
        visible: !!root.inventory?.partial
        muted: true
        text: "Only one app list answered. Some apps may be missing."
    }

    ListView {
        id: list
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        reuseItems: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.matching
        onModelChanged: positionViewAtBeginning()

        delegate: ColumnLayout {
            id: row
            required property var modelData
            readonly property var app: modelData
            readonly property var use: root.usage[app.key]
            readonly property double totalSize: root.total(app)
            readonly property bool expanded: root.expanded === app.key

            anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
            width: list.width - 48
            spacing: 4

            DataRow {
                title: row.app.name + (row.app.update ? " · Update ready" : "")
                detail: row.app.package && row.app.package !== row.app.name ? row.app.package : row.app.source
                value: row.totalSize ? F.bytes(row.totalSize) : "Unknown"
                interactive: true
                onClicked: root.expanded = row.expanded ? "" : row.app.key
            }
            BladeMeter {
                Layout.fillWidth: true
                value: root.matching.length ? row.totalSize / Math.max(1, root.total(root.matching[0])) : 0
                Layout.preferredHeight: Lithic.style.size.hairline * 2
                Layout.bottomMargin: 6
                alertAt: 2
            }
            Loader {
                Layout.fillWidth: true
                active: row.expanded
                visible: active
                sourceComponent: Panel {
                    BodyText { visible: !!text; text: row.app.summary }
                    BodyText {
                        muted: true
                        text: [row.app.source, "Version " + (row.app.version || "unknown"),
                            "App " + (row.app.bytes ? F.bytes(row.app.bytes) : "size unknown"),
                            row.use?.data ? "Your data " + F.bytes(row.use.data) : "",
                            row.use?.cache ? "Cache " + F.bytes(row.use.cache) : ""].filter(Boolean).join(" · ")
                    }
                    Flow {
                        Layout.fillWidth: true
                        spacing: 8
                        enabled: !root.job && !root.changing && !root.busy
                        Action {
                            visible: !root.measuring && !!row.use?.cache
                            text: "Clear cache"
                            onClicked: {
                                const app = row.app
                                manager.confirm("Clear the cache of " + app.name + "?",
                                    "Close " + app.name + " first. This deletes " + F.bytes(row.use.cache)
                                    + ". The app downloads or rebuilds it as needed.", () => root.change(app, true))
                            }
                        }
                        Action {
                            visible: row.app.source === "Ryoku"
                            text: row.app.update ? "Update in Settings" : "Manage in Settings"
                            onClicked: manager.call("OpenSettings", ["ryoku-apps"])
                        }
                        Action {
                            visible: row.app.source !== "Ryoku" && row.app.canRemove
                            text: "Remove"
                            danger: true
                            onClicked: root.remove(row.app)
                        }
                    }
                    BodyText {
                        visible: row.app.source !== "Ryoku" && !row.app.canRemove
                        muted: true
                        text: "This app belongs to the desktop or was installed outside a package manager."
                    }
                }
            }
        }
        footer: ColumnLayout {
            x: 24
            width: list.width - 48
            BodyText { visible: !!root.inventory && !list.count; text: "No matching apps." }
            Action {
                Layout.topMargin: 12
                Layout.bottomMargin: 24
                text: "Open Ryoku apps in Settings"
                onClicked: manager.call("OpenSettings", ["ryoku-apps"])
            }
        }
        ScrollRail { parent: list; anchors.right: parent.right; height: list.height; flickable: list }
    }
}
