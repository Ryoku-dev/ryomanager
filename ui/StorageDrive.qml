import QtQuick
import QtQuick.Layouts
import Lithic
import "Format.js" as F

Panel {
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
    readonly property bool canResize: volume && !disk.readOnly && !region.fixed && (region.min < region.size || region.max > region.size)
    readonly property bool formattable: !!drives.report?.filesystems?.length
    readonly property bool running: drives.running?.disk === disk.id && !!drives.running

    title: disk.name || disk.device || ""

    RowLayout {
        Layout.fillWidth: true
        BodyText {
            muted: true
            text: {
                const buses = {usb: "USB", nvme: "NVMe", image: "Disk image", "sd card": "SD card", sdio: "SD card"}
                const d = card.disk
                return [buses[d.bus] || d.bus, d.device, F.bytes(d.size), d.table ? d.table.toUpperCase() : "No partition table",
                    d.readOnly ? "Read-only" : ""].filter(Boolean).join(" · ")
            }
        }
        Label {
            visible: !!text
            text: card.disk.health === "failing" ? "Failing. Back up now" : card.disk.health === "good" ? "Health good" : ""
            ink: card.disk.health === "failing" ? Lithic.jasper : Lithic.fg2
        }
    }
    Flow {
        Layout.fillWidth: true
        spacing: 8
        Action {
            text: "Activity →"
            visible: card.disk.bus !== "image"
            onClicked: manager.navigate("performance/disk:" + card.disk.device)
        }
        Action {
            text: "Safely remove"
            visible: !!card.disk.canEject && !card.disk.system
            enabled: !card.busy
            onClicked: card.drives.change("eject", card.disk, null)
        }
        Action {
            text: "Erase drive"
            visible: !card.disk.system && !card.disk.readOnly
            enabled: !card.busy
            danger: true
            onClicked: card.drives.edit("setup", card.disk, null)
        }
    }

    StorageMap {
        Layout.fillWidth: true
        visible: card.regions.length > 0
        drives: card.drives
        regions: card.regions
        selected: card.region?.offset ?? -1
        onChosen: r => card.drives.select(card.disk, r)
    }
    BodyText { visible: card.running; text: card.drives.running?.text || "" }
    BladeProgress {
        Layout.fillWidth: true
        visible: card.running
        active: visible
        indeterminate: !card.disk.job?.known
        value: card.disk.job?.progress || 0
    }

    Loader {
        Layout.fillWidth: true
        active: !!card.region
        visible: active
        sourceComponent: ColumnLayout {
            id: current
            readonly property var r: card.region || {}
            spacing: 10
            DataRow {
                title: card.drives.regionName(current.r)
                detail: current.r.kind === "free" ? "Create a volume here or grow the volume before it."
                    : [card.drives.filesystems[current.r.fs]?.label || current.r.fs, current.r.device,
                        card.path || (card.volume ? "Not open" : ""),
                        current.r.system ? "In use by Ryoku" : ""].filter(Boolean).join(" · ")
                value: current.r.used ? F.bytes(current.r.available) + " free" : F.bytes(current.r.size)
            }
            BodyText {
                visible: !!current.r.used
                color: current.r.available < current.r.size * 0.1 ? Lithic.amber : Lithic.fg2
                text: visible ? F.percent(100 * current.r.used / current.r.size) + " of " + F.bytes(current.r.size) + " used" : ""
            }
            BladeMeter {
                Layout.fillWidth: true
                visible: !!current.r.used
                value: visible ? current.r.used / current.r.size : 0
            }
            Flow {
                Layout.fillWidth: true
                spacing: 8
                Action {
                    text: "New volume"
                    primary: true
                    visible: current.r.kind === "free"
                    enabled: !card.busy && card.writable && card.formattable && current.r.size >= 64 * 1024 * 1024
                    onClicked: card.drives.edit("create", card.disk, current.r)
                }
                Action {
                    text: "Open in Files ↗"
                    visible: !!card.path
                    onClicked: manager.call("OpenFolder", [card.path])
                }
                Action {
                    text: "Find large files"
                    visible: !!card.path
                    onClicked: card.drives.scanRequested(card.path)
                }
                Action {
                    text: "Open volume"
                    primary: true
                    visible: card.volume && !card.path
                    enabled: !card.busy
                    onClicked: card.drives.change("mount", card.disk, current.r)
                }
                Action {
                    text: "Resize"
                    visible: card.volume
                    enabled: !card.busy && card.canResize
                    onClicked: card.drives.edit("resize", card.disk, current.r)
                }
                Action {
                    text: current.r.letter ? "Change letter" : "Give it a letter"
                    visible: card.writable && card.volume
                    enabled: !card.busy
                    onClicked: card.drives.edit("letter", card.disk, current.r)
                }
                Action {
                    text: "Rename"
                    visible: card.writable && card.volume
                    enabled: !card.busy
                    onClicked: card.drives.edit("rename", card.disk, current.r)
                }
                Action {
                    text: "Check for errors"
                    visible: card.writable && !!current.r.canCheck
                    enabled: !card.busy
                    onClicked: card.drives.change("check", card.disk, current.r)
                }
                Action {
                    text: "Repair"
                    visible: card.writable && !!current.r.canCheck
                    enabled: !card.busy
                    onClicked: card.drives.edit("repair", card.disk, current.r)
                }
                Action {
                    text: "Apps using it"
                    visible: !!card.path
                    onClicked: manager.navigate("files/" + card.path)
                }
                Action {
                    text: "Close volume"
                    visible: card.volume && !!card.path && !current.r.system
                    enabled: !card.busy
                    onClicked: card.drives.change("unmount", card.disk, current.r)
                }
                Action {
                    text: "Format"
                    visible: card.canFormat
                    enabled: !card.busy && card.formattable
                    danger: true
                    onClicked: card.drives.edit("format", card.disk, current.r)
                }
                Action {
                    text: "Delete"
                    visible: card.canFormat && !!card.disk.table
                    enabled: !card.busy
                    danger: true
                    onClicked: card.drives.edit("delete", card.disk, current.r)
                }
            }
            BodyText {
                visible: !!text
                muted: true
                text: current.r.fixed || (card.volume && !card.canResize && !card.disk.readOnly
                    ? "The files need this much space and no unallocated space follows the volume." : "")
            }
        }
    }
}
