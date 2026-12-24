import QtQuick
import QtQuick.Layouts
import Lithic
import "Apps.js" as Apps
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
    readonly property bool canAct: host.idle
    readonly property string kind: Apps.kindOf(app)
    readonly property bool pending: host.pendingKey === app.key || host.job?.key === app.key
    width: parent ? parent.width : 0
    readonly property var space: LithicTokens.space
    spacing: space.s1

    function details() {
        const facts = [Apps.sourceName(app.source)]
        if (app.package && app.package.toLowerCase() !== app.name.toLowerCase()) facts.push(app.package)
        if (app.version) facts.push(app.version)
        facts.push(total ? F.bytes(total) : Lithic.tr("Size unknown"))
        if (core) facts.push(kind === "system" || !own ? Lithic.tr("Part of your system") : Lithic.tr("Part of Ryoku"))
        if (app.update) facts.push(Lithic.tr("Update ready"))
        else if (!core && !own && !app.canRemove) facts.push(Lithic.tr("Managed outside RyoManager"))
        const lines = [facts.join(" · ")]
        if (usage?.cache || usage?.data) {
            lines.push([app.bytes ? Lithic.tr("App %1").arg(F.bytes(app.bytes)) : "", usage.data ? Lithic.tr("Your data %1").arg(F.bytes(usage.data)) : "",
                usage.cache ? Lithic.tr("Cache %1").arg(F.bytes(usage.cache)) : ""].filter(Boolean).join(" · "))
        }
        return lines.join("\n")
    }

    SettingRow {
        width: parent.width
        first: row.index === 0
        // The icon belongs before the words, so the whole line is the row's control.
        Accessible.name: row.app.name
        Accessible.description: [row.app.summary, row.details()].filter(Boolean).join("\n")
        RowLayout {
            width: row.width
            spacing: row.space.s3
            ProcessIcon {
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                method: "InstalledIcon"
                cache: row.host.icons
                group: ({key: row.app.key, iconKey: row.app.key, name: row.app.name,
                         category: row.kind === "app" || row.kind === "ryoku" ? "apps" : "", unit: row.kind === "system"})
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Label { Layout.fillWidth: true; text: row.app.name; typeRole: "row" }
                Label { Layout.fillWidth: true; visible: !!text; text: row.app.summary || ""; typeRole: "detail"; inkRole: "fg2" }
                Label {
                    Layout.fillWidth: true
                    text: row.details()
                    typeRole: "detail"
                    inkRole: "fg3"
                    wrapMode: Text.Wrap
                    elide: Text.ElideNone
                }
            }
            Grid {
                Layout.alignment: Qt.AlignVCenter
                columns: row.width < 560 ? 1 : 2
                spacing: row.space.s2
                Plaque {
                    visible: row.hasCache
                    busy: row.pending && row.host.clearing
                    enabled: row.canAct
                    kind: "quiet"
                    small: true
                    glyph: "cleaning_services"
                    text: Lithic.tr("Clear cache")
                    accessibleName: Lithic.tr("Clear the cache of %1").arg(row.app.name)
                    onClicked: {
                        const app = row.app
                        const page = row.host
                        manager.confirm(Lithic.tr("Clear the cache of %1?").arg(app.name),
                            Lithic.tr("Close %1 first. This deletes %2. The app downloads or rebuilds it as needed.")
                                .arg(app.name).arg(F.bytes(row.usage.cache)), () => page.change(app, true))
                    }
                }
                Plaque {
                    visible: !!row.app.update || (row.own && !row.core && !row.app.canRemove)
                    kind: row.app.update ? "tonal" : "quiet"
                    small: true
                    glyph: row.app.update ? "download" : "open_in_new"
                    text: row.app.update ? Lithic.tr("Update") : Lithic.tr("Manage")
                    accessibleName: (row.app.update ? Lithic.tr("Update %1") : Lithic.tr("Manage %1")).arg(row.app.name)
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
                    text: Lithic.tr("Remove")
                    accessibleName: Lithic.tr("Remove %1").arg(row.app.name)
                    onClicked: row.host.askRemove(row.app)
                }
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
