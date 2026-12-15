import QtQuick
import Lithic
import "Format.js" as F

Column {
    id: row
    required property var host
    required property var app
    required property int index
    required property double total
    readonly property var usage: host.usage[app.key]
    readonly property bool core: app.builtin
    readonly property bool own: app.source === "Ryoku"
    readonly property bool hasCache: !!usage?.cache && !host.measuring
    readonly property bool canAct: !host.busy && !host.job && !host.changing
    readonly property bool pending: host.pendingKey === app.key || host.job?.key === app.key
    width: parent ? parent.width : 0
    readonly property var space: LithicTokens.space
    spacing: space.s1

    function details() {
        const facts = [host.sourceName(app.source)]
        if (app.package && app.package.toLowerCase() !== app.name.toLowerCase()) facts.push(app.package)
        if (app.version) facts.push(app.version)
        facts.push(total ? F.bytes(total) : "Size unknown")
        if (core) facts.push("Part of Ryoku")
        if (app.update) facts.push("Update ready")
        else if (!core && !own && !app.canRemove) facts.push("Managed outside RyoManager")
        const lines = app.summary ? [app.summary] : []
        lines.push(facts.join(" · "))
        if (usage?.cache || usage?.data) {
            lines.push([app.bytes ? "App " + F.bytes(app.bytes) : "", usage.data ? "Your data " + F.bytes(usage.data) : "",
                usage.cache ? "Cache " + F.bytes(usage.cache) : ""].filter(Boolean).join(" · "))
        }
        return lines.join("\n")
    }

    SettingRow {
        width: parent.width
        first: row.index === 0
        title: row.app.name
        detail: row.details()
        Grid {
            columns: row.width < 560 ? 1 : 2
            spacing: row.space.s2
            Plaque {
                visible: row.hasCache
                busy: row.pending && row.host.clearing
                enabled: row.canAct
                kind: "quiet"
                small: true
                glyph: "cleaning_services"
                text: "Clear cache"
                accessibleName: "Clear the cache of " + row.app.name
                onClicked: {
                    const app = row.app
                    const page = row.host
                    manager.confirm("Clear the cache of " + app.name + "?",
                        "Close " + app.name + " first. This deletes " + F.bytes(row.usage.cache)
                        + ". The app downloads or rebuilds it as needed.", () => page.change(app, true))
                }
            }
            Plaque {
                visible: !!row.app.update || (row.own && !row.core && !row.app.canRemove)
                kind: row.app.update ? "tonal" : "quiet"
                small: true
                glyph: row.app.update ? "download" : "open_in_new"
                text: row.app.update ? "Update" : "Manage"
                accessibleName: text + " " + row.app.name
                onClicked: {
                    if (row.app.package === "ryomanager") manager.navigate("about")
                    else manager.call("OpenSettings", [row.core ? "updates" : "ryoku-apps"])
                }
            }
            Plaque {
                visible: !row.core && row.app.canRemove
                enabled: row.canAct
                busy: row.pending && !row.host.clearing
                kind: "quiet"
                small: true
                glyph: "delete"
                text: "Remove"
                accessibleName: "Remove " + row.app.name
                onClicked: row.host.askRemove(row.app)
            }
        }
    }

    Label {
        width: parent.width
        visible: row.host.blockedKey === row.app.key
        typeRole: "detail"
        inkRole: "fg2"
        text: visible ? row.host.blockedReason : ""
        wrapMode: Text.Wrap
        elide: Text.ElideNone
    }
}
