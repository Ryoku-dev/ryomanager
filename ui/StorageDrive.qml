import QtQuick
import QtQuick.Layouts
import Lithic
import "Format.js" as F

Slab {
    id: card

    required property var drives
    required property var disk
    readonly property var regions: disk.regions || []
    readonly property var region: regions.find(r => r.offset === drives.selected[disk.id])
        || regions.find(r => r.mounts?.includes("/"))
        || regions.reduce((best, r) => !best || r.size > best.size ? r : best, null)
    readonly property string path: region?.mounts?.[0] || ""
    readonly property bool busy: !!drives.running
    readonly property bool volume: region?.kind === "volume"
    readonly property bool writable: !!region && !region.system && !disk.readOnly
    readonly property bool canFormat: writable && ["volume", "raw", "swap", "locked"].includes(region.kind)
    readonly property bool formattable: !!drives.report?.filesystems?.length
    readonly property bool running: drives.running?.disk === disk.id && !!drives.running

    readonly property var space: LithicTokens.space
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    group: false

    Column {
        width: parent.width
        spacing: card.space.s3

        SettingRow {
            width: parent.width
            first: true
            title: card.disk.name || card.disk.device || ""
            detail: {
                const buses = {usb: "USB", nvme: "NVMe", image: Lithic.tr("Disk image"), "sd card": Lithic.tr("SD card"), sdio: Lithic.tr("SD card")}
                const d = card.disk
                return [buses[d.bus] || d.bus, d.device, F.bytes(d.size), d.table ? d.table.toUpperCase() : Lithic.tr("No partition table"),
                    d.readOnly ? Lithic.tr("Read-only") : "", d.health === "good" ? Lithic.tr("Health good") : ""].filter(Boolean).join(" · ")
            }
            Grid {
                columns: card.width < 620 ? 1 : 2
                spacing: card.space.s2
                Plaque {
                    kind: "quiet"
                    small: true
                    glyph: "monitoring"
                    text: Lithic.tr("Activity")
                    visible: card.disk.bus !== "image"
                    onClicked: manager.navigate("performance/disk:" + card.disk.device)
                }
                Plaque {
                    kind: "tonal"
                    small: true
                    glyph: "eject"
                    text: Lithic.tr("Safely remove")
                    visible: !!card.disk.canEject && !card.disk.system
                    enabled: !card.busy
                    onClicked: card.drives.change("eject", card.disk, null)
                }
            }
        }
        Label {
            visible: card.disk.health === "failing"
            text: Lithic.tr("This drive is failing. Back up your files now.")
            ink: Lithic.jasper
            wrapMode: Text.Wrap
            width: parent.width
        }
        StorageMap {
            width: parent.width
            visible: card.regions.length > 0
            drives: card.drives
            regions: card.regions
            selected: card.region?.offset ?? -1
            onChosen: r => card.drives.select(card.disk, r)
        }
        BodyText { width: parent.width; visible: card.running; text: card.drives.running?.text || "" }
        BladeProgress {
            width: parent.width
            visible: card.running
            active: visible
            indeterminate: !card.disk.job?.known
            value: card.disk.job?.progress || 0
        }

        SettingRow {
            id: current
            readonly property var r: card.region || {}
            width: parent.width
            first: true
            visible: !!card.region
            title: card.drives.regionName(current.r)
            detail: {
                if (r.kind === "free") return Lithic.tr("%1 available for a new volume or for the volume before it.").arg(F.bytes(r.size))
                const lines = [[card.drives.filesystems[r.fs]?.label || r.fs, r.device, card.path || (card.volume ? Lithic.tr("Not open") : ""),
                    r.system ? Lithic.tr("In use by Ryoku") : ""].filter(Boolean).join(" · ")]
                if (r.used) lines.push(Lithic.tr("%1 free · %2 of %3 used").arg(F.bytes(r.available)).arg(F.percent(100 * r.used / r.size)).arg(F.bytes(r.size)))
                const reason = card.volume ? card.drives.resizeBlock(card.disk, r) : r.fixed
                if (reason) lines.push(reason)
                return lines.join("\n")
            }
            Grid {
                columns: card.width < 690 ? 1 : 2
                spacing: card.space.s2
                Plaque {
                    text: Lithic.tr("New volume")
                    glyph: "add"
                    kind: "tonal"
                    small: true
                    visible: current.r.kind === "free"
                    enabled: !card.busy && card.writable && card.formattable && current.r.size >= 64 * 1024 * 1024
                    onClicked: card.drives.edit("create", card.disk, current.r)
                }
                Plaque {
                    text: Lithic.tr("Open in Files")
                    glyph: "open_in_new"
                    kind: "quiet"
                    small: true
                    visible: !!card.path
                    onClicked: manager.call("OpenFolder", [card.path])
                }
                Plaque {
                    text: Lithic.tr("Find large files")
                    glyph: "folder_open"
                    kind: "tonal"
                    small: true
                    visible: !!card.path
                    onClicked: card.drives.scanRequested(card.path)
                }
                Plaque {
                    text: Lithic.tr("Open volume")
                    glyph: "folder_open"
                    kind: "tonal"
                    small: true
                    visible: card.volume && !card.path
                    enabled: !card.busy
                    onClicked: card.drives.change("mount", card.disk, current.r)
                }
            }
        }

        Disclosure {
            id: options
            width: parent.width
            visible: card.volume || card.canFormat || (!card.disk.readOnly && !card.disk.system)
            text: Lithic.tr("Drive and volume options")
            accessibleName: Lithic.tr("Options for %1").arg(current.title || card.disk.name || card.disk.device || "")
            Flow {
                width: parent.width
                spacing: card.space.s2
                Action {
                    text: Lithic.tr("Resize")
                    visible: card.volume
                    enabled: !card.busy
                    onClicked: card.drives.edit("resize", card.disk, current.r)
                }
                Action {
                    text: current.r.letter ? Lithic.tr("Change letter") : Lithic.tr("Give it a letter")
                    visible: card.writable && card.volume
                    enabled: !card.busy
                    onClicked: card.drives.edit("letter", card.disk, current.r)
                }
                Action {
                    text: Lithic.tr("Rename")
                    visible: card.writable && card.volume
                    enabled: !card.busy
                    onClicked: card.drives.edit("rename", card.disk, current.r)
                }
                Action {
                    text: Lithic.tr("Check for errors")
                    visible: card.writable && !!current.r.canCheck
                    enabled: !card.busy
                    onClicked: card.drives.change("check", card.disk, current.r)
                }
                Action {
                    text: Lithic.tr("Repair")
                    visible: card.writable && !!current.r.canCheck
                    enabled: !card.busy
                    onClicked: card.drives.edit("repair", card.disk, current.r)
                }
                Action {
                    text: Lithic.tr("Apps using it")
                    visible: !!card.path
                    onClicked: manager.navigate("files/" + card.path)
                }
                Action {
                    text: Lithic.tr("Close volume")
                    visible: card.volume && !!card.path && !current.r.system
                    enabled: !card.busy
                    onClicked: card.drives.change("unmount", card.disk, current.r)
                }
            }
            Item { width: parent.width; height: card.space.s2; visible: card.volume && !card.disk.readOnly && !card.disk.system }
            Flow {
                width: parent.width
                spacing: card.space.s2
                Action {
                    text: Lithic.tr("Format")
                    glyph: "hard_drive"
                    visible: card.canFormat
                    enabled: !card.busy && card.formattable
                    danger: true
                    onClicked: card.drives.edit("format", card.disk, current.r)
                }
                Action {
                    text: Lithic.tr("Delete volume")
                    glyph: "delete"
                    visible: card.canFormat && !!card.disk.table
                    enabled: !card.busy
                    danger: true
                    onClicked: card.drives.edit("delete", card.disk, current.r)
                }
                Action {
                    text: Lithic.tr("Erase drive")
                    glyph: "delete_forever"
                    visible: !card.disk.system && !card.disk.readOnly
                    enabled: !card.busy
                    danger: true
                    onClicked: card.drives.edit("setup", card.disk, null)
                }
            }
        }
    }
}
