import QtQuick
import QtQuick.Layouts
import Lithic
import "Format.js" as F

PageView {
    id: root
    signal scanRequested(string path)

    property var report: null
    property var selected: ({})
    property var running: null
    property var shrunk: null
    property bool reading: false
    property bool again: false
    property string errorMessage: ""
    readonly property var disks: report?.disks || []
    readonly property var filesystems: ({
        ext4:  {label: "Linux (ext4)", limit: 16, help: "Windows and macOS cannot read it."},
        btrfs: {label: "Linux with snapshots (Btrfs)", limit: 255, help: "Supports compression, snapshots and resizing while in use."},
        ntfs:  {label: "Windows (NTFS)", limit: 32, help: "Share large files with Windows."},
        exfat: {label: "Any computer (exFAT)", limit: 11, help: "Useful for USB drives. Its size cannot change later."},
        vfat:  {label: "Older devices (FAT32)", limit: 11, help: "For cameras, consoles and boot media. Files must be under 4 GB."},
        xfs:   {label: "Linux, large files (XFS)", limit: 12, help: "It can grow later but cannot shrink."},
        f2fs:  {label: "Linux, flash storage (F2FS)", limit: 255, help: "For memory cards. It can grow later but cannot shrink."}
    })

    function regionName(region) {
        if (!region) return ""
        if (region.kind === "free") return "Unallocated"
        const names = {swap: "Swap", locked: "Encrypted", member: "Part of a larger volume",
                       container: "Extended area", raw: "No file system"}
        const name = region.label || (region.mounts?.includes("/") ? "Ryoku" : "")
            || names[region.kind] || region.device || "Unnamed volume"
        return name + (region.letter ? " (" + region.letter + ":)" : "")
    }

    function select(disk, region) {
        selected = Object.assign({}, selected, {[disk.id]: region.offset})
    }

    function resizeBlock(disk, region) {
        if (disk.readOnly) return "This drive is read-only."
        if (region.fixed) return region.fixed
        if (region.min < region.size || region.max > region.size) return ""
        const shrink = region.shrinkReserve
            ? "Free up space and refresh to shrink this volume. RyoManager currently needs "
                + F.bytes(region.shrinkReserve) + " free after shrinking."
            : "This file system cannot shrink while in use."
        return shrink + " Growing requires unallocated space directly after the volume."
    }

    function refresh() {
        if (reading) {
            again = true
            return
        }
        reading = true
        manager.call("Disks", [], result => {
            report = result
            errorMessage = ""
            reading = false
            if (again) {
                again = false
                refresh()
            } else if (shrunk) {
                const disk = disks.find(d => d.id === shrunk.disk)
                const freed = disk?.regions?.find(r => r.kind === "free" && r.offset > shrunk.offset)
                if (freed) {
                    select(disk, freed)
                    manager.notify(F.bytes(freed.size) + " are unallocated. You can create a volume there.")
                }
                shrunk = null
            }
        }, error => {
            reading = again = false
            errorMessage = error
        })
    }

    // Dialogs keep the original selection. A device path can be reused after a
    // hotplug, so also compare the last reported layout before destructive work.
    function sameLayout(disk) {
        const now = disks.find(d => d.id === disk.id)
        if (!now || now.name !== disk.name || now.size !== disk.size || now.table !== disk.table
            || now.regions.length !== disk.regions.length) return false
        return now.regions.every((part, i) => {
            const old = disk.regions[i]
            return part.id === old.id && part.uuid === old.uuid && part.label === old.label
                && part.offset === old.offset && part.size === old.size
        })
    }

    function edit(action, disk, region) {
        if (running) return
        const name = regionName(region)
        const drive = disk.name || disk.device
        if (action === "setup") {
            manager.confirm("Erase " + drive + "?",
                "Every volume on " + disk.device + " (" + F.bytes(disk.size) + ") will be erased. This cannot be undone.",
                () => change(action, disk, null), drive)
        } else if (action === "delete") {
            manager.confirm("Delete " + name + "?",
                "Everything on " + region.device + " will be erased and " + F.bytes(region.size)
                + " will become unallocated. This cannot be undone.",
                () => change(action, disk, region), region.label || region.device)
        } else if (action === "repair") {
            manager.confirm("Repair " + name + "?",
                "Back up your files and close them first. Repair unmounts the volume and may change damaged files.",
                () => change(action, disk, region))
        } else {
            const dialog = volumeDialog.createObject(root, {drives: root, report, disk, region, task: action})
            dialog.open()
        }
    }

    function change(action, disk, region, extra = {}) {
        if (running) return
        if (["format", "delete", "setup", "create", "resize"].includes(action) && !sameLayout(disk)) {
            manager.notify("The drive changed. Check the new layout and try again.")
            return
        }
        const subject = region && action !== "create" ? regionName(region) : disk.name || disk.device
        const verb = {mount: "Opening", unmount: "Closing", eject: "Preparing to remove", check: "Checking",
            repair: "Repairing", rename: "Renaming", letter: "Changing the letter of", resize: "Resizing",
            create: "Creating a volume on", format: "Formatting", delete: "Deleting", setup: "Erasing"}
        running = {disk: disk.id, text: verb[action] + " " + subject + "…"}
        const args = Object.assign({action, disk: disk.id, id: region?.id || "", uuid: region?.uuid || "",
            offset: region?.offset || 0, size: region?.size || 0, target: 0, name: "", letter: "", fs: ""}, extra)
        manager.call("ChangeDisk", [args], () => {
            running = null
            if (action === "resize" && args.target < region.size)
                shrunk = args
            const message = {
                eject: subject + " can be unplugged now.",
                check: subject + " has no errors.",
                repair: subject + " is repaired.",
                resize: subject + " was resized.",
                setup: subject + " is empty. Create a volume in the unallocated space.",
                delete: subject + " is deleted. Its space is unallocated.",
                create: (args.name || "The new volume") + (args.letter ? " (" + args.letter + ":)" : "") + " is ready."
            }[action]
            if (message) manager.notify(message)
            refresh()
        }, error => {
            running = null
            manager.notify(error)
            refresh()
        })
    }

    Component.onCompleted: refresh()
    Connections {
        target: manager
        function onEventReceived(name, data) {
            if (name === "disks") root.refresh()
        }
    }
    Timer {
        interval: 700
        repeat: true
        running: !!root.running
        onTriggered: if (!root.reading) root.refresh()
    }
    Component { id: volumeDialog; StorageVolumeDialog { onClosed: destroy() } }

    RowLayout {
        Layout.fillWidth: true
        BodyText {
            muted: true
            typeRole: "detail"
            text: root.report ? root.disks.length + (root.disks.length === 1 ? " drive connected" : " drives connected") : root.reading ? "Reading drives…" : "Drives unavailable"
        }
        Plaque { kind: "quiet"; small: true; glyph: "refresh"; text: "Refresh"; enabled: !root.running && !root.reading; onClicked: root.refresh() }
    }
    BodyText { visible: !!text; text: root.errorMessage; color: Lithic.amber }
    BodyText { visible: !!root.report && !root.disks.length; text: "No drives found." }
    Repeater {
        // Keep buttons, keyboard focus and scroll position through progress polls.
        model: root.disks.length
        StorageDrive {
            required property int index
            drives: root
            disk: root.disks[index] || {}
        }
    }
}
