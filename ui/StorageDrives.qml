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
        ext4:  {label: Lithic.tr("Linux (ext4)"), limit: 16, help: Lithic.tr("Windows and macOS cannot read it.")},
        btrfs: {label: Lithic.tr("Linux with snapshots (Btrfs)"), limit: 255, help: Lithic.tr("Supports compression, snapshots and resizing while in use.")},
        ntfs:  {label: Lithic.tr("Windows (NTFS)"), limit: 32, help: Lithic.tr("Share large files with Windows.")},
        exfat: {label: Lithic.tr("Any computer (exFAT)"), limit: 11, help: Lithic.tr("Useful for USB drives. Its size cannot change later.")},
        vfat:  {label: Lithic.tr("Older devices (FAT32)"), limit: 11, help: Lithic.tr("For cameras, consoles and boot media. Files must be under 4 GB.")},
        xfs:   {label: Lithic.tr("Linux, large files (XFS)"), limit: 12, help: Lithic.tr("It can grow later but cannot shrink.")},
        f2fs:  {label: Lithic.tr("Linux, flash storage (F2FS)"), limit: 255, help: Lithic.tr("For memory cards. It can grow later but cannot shrink.")}
    })

    function regionName(region) {
        if (!region) return ""
        if (region.kind === "free") return Lithic.tr("Unallocated")
        const names = {swap: Lithic.tr("Swap"), locked: Lithic.tr("Encrypted"), member: Lithic.tr("Part of a larger volume"),
                       container: Lithic.tr("Extended area"), raw: Lithic.tr("No file system")}
        const name = region.label || (region.mounts?.includes("/") ? "Ryoku" : "")
            || names[region.kind] || region.device || Lithic.tr("Unnamed volume")
        return name + (region.letter ? " (" + region.letter + ":)" : "")
    }

    function select(disk, region) {
        selected = Object.assign({}, selected, {[disk.id]: region.offset})
    }

    function resizeBlock(disk, region) {
        if (disk.readOnly) return Lithic.tr("This drive is read-only.")
        if (region.fixed) return region.fixed
        if (region.min < region.size || region.max > region.size) return ""
        const shrink = region.shrinkReserve
            ? Lithic.tr("Free up space and refresh to shrink this volume. RyoManager currently needs %1 free after shrinking.")
                .arg(F.bytes(region.shrinkReserve))
            : Lithic.tr("This file system cannot shrink while in use.")
        return shrink + " " + Lithic.tr("Growing requires unallocated space directly after the volume.")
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
                    manager.notify(Lithic.tr("%1 are unallocated. You can create a volume there.").arg(F.bytes(freed.size)))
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
            manager.confirm(Lithic.tr("Erase %1?").arg(drive),
                Lithic.tr("Every volume on %1 (%2) will be erased. This cannot be undone.").arg(disk.device).arg(F.bytes(disk.size)),
                () => change(action, disk, null), drive)
        } else if (action === "delete") {
            manager.confirm(Lithic.tr("Delete %1?").arg(name),
                Lithic.tr("Everything on %1 will be erased and %2 will become unallocated. This cannot be undone.")
                    .arg(region.device).arg(F.bytes(region.size)),
                () => change(action, disk, region), region.label || region.device)
        } else if (action === "repair") {
            manager.confirm(Lithic.tr("Repair %1?").arg(name),
                Lithic.tr("Back up your files and close them first. Repair unmounts the volume and may change damaged files."),
                () => change(action, disk, region))
        } else {
            const dialog = volumeDialog.createObject(root, {drives: root, report, disk, region, task: action})
            dialog.open()
        }
    }

    function change(action, disk, region, extra = {}) {
        if (running) return
        if (["format", "delete", "setup", "create", "resize"].includes(action) && !sameLayout(disk)) {
            manager.notify(Lithic.tr("The drive changed. Check the new layout and try again."))
            return
        }
        const subject = region && action !== "create" ? regionName(region) : disk.name || disk.device
        const verb = {mount: Lithic.tr("Opening %1…"), unmount: Lithic.tr("Closing %1…"), eject: Lithic.tr("Preparing to remove %1…"),
            check: Lithic.tr("Checking %1…"), repair: Lithic.tr("Repairing %1…"), rename: Lithic.tr("Renaming %1…"),
            letter: Lithic.tr("Changing the letter of %1…"), resize: Lithic.tr("Resizing %1…"), create: Lithic.tr("Creating a volume on %1…"),
            format: Lithic.tr("Formatting %1…"), delete: Lithic.tr("Deleting %1…"), setup: Lithic.tr("Erasing %1…")}
        running = {disk: disk.id, text: verb[action].arg(subject)}
        const args = Object.assign({action, disk: disk.id, id: region?.id || "", uuid: region?.uuid || "",
            offset: region?.offset || 0, size: region?.size || 0, target: 0, name: "", letter: "", fs: ""}, extra)
        manager.call("ChangeDisk", [args], () => {
            running = null
            if (action === "resize" && args.target < region.size)
                shrunk = args
            const message = {
                eject: Lithic.tr("%1 can be unplugged now.").arg(subject),
                check: Lithic.tr("%1 has no errors.").arg(subject),
                repair: Lithic.tr("%1 is repaired.").arg(subject),
                resize: Lithic.tr("%1 was resized.").arg(subject),
                setup: Lithic.tr("%1 is empty. Create a volume in the unallocated space.").arg(subject),
                delete: Lithic.tr("%1 is deleted. Its space is unallocated.").arg(subject),
                create: Lithic.tr("%1 is ready.").arg((args.name || Lithic.tr("The new volume")) + (args.letter ? " (" + args.letter + ":)" : ""))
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
            text: root.report ? (root.disks.length === 1 ? Lithic.tr("%1 drive connected") : Lithic.tr("%1 drives connected")).arg(root.disks.length)
                : root.reading ? Lithic.tr("Reading drives…") : Lithic.tr("Drives unavailable")
        }
        Plaque { kind: "quiet"; small: true; glyph: "refresh"; text: Lithic.tr("Refresh"); enabled: !root.running && !root.reading; onClicked: root.refresh() }
    }
    BodyText { visible: !!text; text: root.errorMessage; color: Lithic.amber }
    BodyText { visible: !!root.report && !root.disks.length; text: Lithic.tr("No drives found.") }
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
