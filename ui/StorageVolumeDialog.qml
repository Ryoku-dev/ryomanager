import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQ
import Lithic
import "Format.js" as F

Dialog {
    id: dialog
    objectName: "volumeEditor"

    required property var drives
    required property var report
    required property var disk
    required property var region
    required property string task

    readonly property double mib: 1024 * 1024
    readonly property double gib: 1024 * mib
    readonly property bool create: task === "create"
    readonly property bool format: task === "format"
    readonly property string blocked: task === "resize" ? drives.resizeBlock(disk, region) : ""
    readonly property bool offerScan: !!blocked && !!region.shrinkReserve && !!region.mounts?.length
    readonly property bool sizing: create || (task === "resize" && !blocked)
    readonly property double minimum: create ? 64 * mib : region.min
    readonly property double maximum: create ? region.size : region.max
    readonly property string subject: drives.regionName(region)
    readonly property string requiredName: region.label || region.device || ""
    readonly property var types: report.filesystems || []
    readonly property var letters: {
        const available = (report.letters || []).slice()
        if (region.letter && !available.includes(region.letter)) available.push(region.letter)
        return [""].concat(available.sort())
    }
    readonly property string verb: ({"create": Lithic.tr("Create volume"), "resize": Lithic.tr("Resize"), "rename": Lithic.tr("Rename"),
        "letter": Lithic.tr("Set letter"), "format": Lithic.tr("Format")})[task]
    property string letter: region.letter || (create || task === "letter" ? letters[1] || "" : "")
    property string fs: {
        const preferred = disk.removable ? ["exfat", "ext4"] : ["ext4", "btrfs"]
        if (format) preferred.unshift(region.fs)
        return preferred.find(value => types.includes(value)) || types[0] || ""
    }
    property double target: region.size
    readonly property double delta: target - region.size
    readonly property string nameError: {
        if (!nameField.visible) return ""
        const limit = drives.filesystems[task === "rename" ? region.fs : fs]?.limit || 16
        const name = nameField.text.trim()
        if (/[/\\\x00-\x1f\x7f-\x9f]/.test(name)) return Lithic.tr("Leave out slashes and control characters.")
        // Linux measures the encoded label in bytes.
        if (encodeURIComponent(name).replace(/%[0-9A-F]{2}/g, "_").length > limit)
            return Lithic.tr("This file system allows at most %1 bytes.").arg(limit)
        return ""
    }
    readonly property bool ready: !blocked && !nameError && (!sizing || (target >= minimum && target <= maximum))
        && (task !== "resize" || Math.abs(delta) >= mib)
        && (!(create || format) || !!fs)
        && (!format || (!!requiredName && typed.text === requiredName))

    function gibText(bytes) {
        return String(Number((bytes / gib).toFixed(3)))
    }

    function sizeFromInput() {
        const requested = Number(sizeInput.text.trim().replace(",", ".")) * gib
        if (!isFinite(requested) || requested <= 0 || requested > maximum + mib || requested < minimum - mib) {
            target = 0
            return
        }
        target = requested > maximum - 2 * mib ? maximum : Math.max(minimum, Math.floor(requested / mib) * mib)
    }

    // Preview with the same volume map, including the space left behind or consumed.
    function preview() {
        const out = []
        let free = 0
        for (const item of disk.regions) {
            if (item.offset === region.offset) {
                out.push(Object.assign({}, item, {kind: "volume", size: target,
                    fs: create ? fs : item.fs, letter: create ? letter : item.letter,
                    label: create ? nameField.text.trim() : item.label}))
                free = item.size - target
            } else if (free && item.kind === "free") {
                if (item.size + free > mib)
                    out.push(Object.assign({}, item, {size: item.size + free, offset: item.offset - free}))
                free = 0
            } else {
                if (free > mib) out.push({kind: "free", size: free, offset: item.offset - free})
                free = 0
                out.push(item)
            }
        }
        if (free > mib) out.push({kind: "free", size: free, offset: region.offset + target})
        return out
    }

    parent: QQ.Overlay.overlay
    dialogWidth: 560
    title: blocked ? Lithic.tr("Cannot resize %1").arg(subject) : create ? Lithic.tr("New volume")
        : task === "letter" ? Lithic.tr("Drive letter for %1").arg(subject)
        : ({"resize": Lithic.tr("Resize %1"), "rename": Lithic.tr("Rename %1"), "format": Lithic.tr("Format %1?")}[task] || "").arg(subject)
    actions: blocked ? (offerScan ? [{text: Lithic.tr("Close")}, {text: Lithic.tr("Find large files"), kind: "gold"}] : [{text: Lithic.tr("Close")}])
                     : [{text: Lithic.tr("Cancel")}, {text: verb, kind: format ? "danger" : "gold", enabled: ready}]
    onActionTriggered: index => {
        if (index === 1 && offerScan) drives.scanRequested(region.mounts[0])
        if (index !== 1 || !ready) return
        const fields = {}
        if (sizing) fields.target = target
        if (create || format) fields.fs = fs
        if (create || format || task === "letter") fields.letter = letter
        if (create || format || task === "rename") fields.name = nameField.text.trim()
        drives.change(task, disk, region, fields)
    }

    Flickable {
        id: body
        width: parent.width
        implicitHeight: Math.min(form.implicitHeight, Math.max(100, (dialog.parent?.height || 640) - 220))
        contentWidth: width
        contentHeight: form.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        // Keep the focused field visible as the dialog scrolls on smaller displays.
        function reveal(field) {
            const top = field.mapToItem(contentItem, 0, 0).y
            if (top < contentY) contentY = top
            else if (top + field.height > contentY + height) contentY = top + field.height - height
        }
        ColumnLayout {
            id: form
            // the scroll rail's grab area reaches s2 past it, so the fields stop short of it
            width: body.width - rail.implicitWidth - LithicTokens.space.s2
            spacing: 12
            BodyText {
                text: {
                    switch (dialog.task) {
                    case "create":
                        return (dialog.disk.table ? "" : Lithic.tr("A partition table will be added first.") + " ")
                            + Lithic.tr("The new volume will be formatted, named and opened on %1.").arg(dialog.disk.device)
                    case "rename": return Lithic.tr("The new name appears in Files and here.")
                    case "letter": return Lithic.tr("A drive letter opens the volume under /mnt/ at every restart.")
                    case "format": return Lithic.tr("All files on %1 (%2) will be erased. This cannot be undone.")
                        .arg(dialog.region.device).arg(F.bytes(dialog.region.size))
                    default:
                        if (dialog.blocked) return dialog.blocked
                        if (!dialog.target) return Lithic.tr("Enter a size within the range below.")
                        if (dialog.target && dialog.delta < 0) return Lithic.tr("Frees %1 as unallocated space.").arg(F.bytes(-dialog.delta))
                        if (dialog.delta > 0) return Lithic.tr("Adds %1 from the adjacent unallocated space.").arg(F.bytes(dialog.delta))
                        return Lithic.tr("Choose the new volume size. Growing a volume requires unallocated space directly after it.")
                    }
                }
            }
            StorageMap {
                Layout.fillWidth: true
                visible: dialog.sizing
                drives: dialog.drives
                regions: visible && dialog.target ? dialog.preview() : dialog.disk.regions || []
            }
            RowLayout {
                visible: dialog.sizing
                Layout.fillWidth: true
                Slider {
                    Layout.fillWidth: true
                    onActiveFocusChanged: if (activeFocus) body.reveal(this)
                    accessibleName: Lithic.tr("Volume size")
                    from: dialog.minimum
                    to: dialog.maximum
                    stepSize: dialog.mib
                    value: dialog.target || dialog.region.size
                    onMoved: {
                        dialog.target = value > to - 2 * dialog.mib ? to : Math.max(from, Math.floor(value / stepSize) * stepSize)
                        sizeInput.text = dialog.gibText(dialog.target)
                    }
                }
                TextField {
                    id: sizeInput
                    objectName: "volumeSize"
                    Layout.preferredWidth: 128
                    label: Lithic.tr("Size in GiB")
                    text: dialog.gibText(dialog.region.size)
                    inputMethodHints: Qt.ImhFormattedNumbersOnly
                    onTextEdited: dialog.sizeFromInput()
                    onActiveFocusChanged: if (activeFocus) body.reveal(this)
                }
            }
            BodyText {
                visible: dialog.sizing
                color: dialog.target ? Lithic.fg2 : Lithic.jasper
                text: Lithic.tr("Choose between %1 and %2 GiB.").arg(dialog.gibText(dialog.minimum)).arg(dialog.gibText(dialog.maximum))
                    + (dialog.task === "resize" && dialog.region.offline ? " " + Lithic.tr("The volume will be closed. Save your work and close its files first.") : "")
                    + (dialog.task === "resize" && dialog.region.system ? " " + Lithic.tr("Keep this computer plugged in and back up important files.") : "")
            }
            TextField {
                id: nameField
                Layout.fillWidth: true
                visible: dialog.create || dialog.format || dialog.task === "rename"
                label: Lithic.tr("Name")
                placeholderText: Lithic.tr("Games")
                text: dialog.format || dialog.task === "rename" ? dialog.region.label : ""
                errorText: dialog.nameError
                onActiveFocusChanged: if (activeFocus) body.reveal(this)
            }
            RowLayout {
                visible: dialog.create || dialog.format || dialog.task === "letter"
                BodyText { text: Lithic.tr("Drive letter") }
                Choice {
                    onActiveFocusChanged: if (activeFocus) body.reveal(this)
                    Accessible.name: Lithic.tr("Drive letter")
                    options: dialog.letters.map(letter => letter ? letter + ":" : Lithic.tr("No letter"))
                    currentIndex: dialog.letters.indexOf(dialog.letter)
                    onSelected: index => dialog.letter = dialog.letters[index]
                }
            }
            RowLayout {
                visible: dialog.create || dialog.format
                BodyText { text: Lithic.tr("File system") }
                Choice {
                    Layout.preferredWidth: Math.min(310, form.width * 0.7)
                    onActiveFocusChanged: if (activeFocus) body.reveal(this)
                    Accessible.name: Lithic.tr("File system")
                    options: dialog.types.map(type => dialog.drives.filesystems[type]?.label || type)
                    currentIndex: dialog.types.indexOf(dialog.fs)
                    onSelected: index => dialog.fs = dialog.types[index]
                }
            }
            BodyText {
                visible: (dialog.create || dialog.format) && !!text
                muted: true
                text: dialog.drives.filesystems[dialog.fs]?.help || ""
            }
            BodyText { visible: dialog.format; text: Lithic.tr("Type “%1” to confirm.").arg(dialog.requiredName) }
            TextField {
                id: typed
                Layout.fillWidth: true
                visible: dialog.format
                placeholderText: Lithic.tr("Volume name or device")
                onActiveFocusChanged: if (activeFocus) body.contentY = Math.max(0, body.contentHeight - body.height)
            }
        }
        ScrollRail { id: rail; parent: body; anchors.right: parent.right; height: body.height; flickable: body }
    }
}
