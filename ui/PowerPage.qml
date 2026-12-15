import QtQuick
import QtQuick.Layouts
import Lithic
import "Format.js" as F

PageView {
    id: page
    property var report: null
    property string pending: ""
    property string errorMessage: ""
    property string previous: ""
    readonly property var battery: manager.snapshot?.energy
    readonly property var names: ({"power-saver": "Power saver", "balanced": "Balanced", "performance": "Performance"})
    readonly property var profiles: (report?.profiles || []).filter(id => Object.keys(names).includes(id))
    readonly property var limits: {
        const options = [60, 70, 80, 90, 100]
        const n = report?.charge_limit
        if (n && !options.includes(n)) options.push(n)
        return options.sort((a, b) => a - b)
    }

    function request(method, args, undo) {
        if (pending) return
        pending = method
        errorMessage = ""
        manager.call(method, args, result => {
            if (report?.active_profile !== result.active_profile) previous = ""
            if (method === "SetPowerProfile" && !undo) {
                previous = args[0]
                expire.restart()
            }
            report = result
            pending = ""
        }, message => {
            pending = ""
            errorMessage = message
        })
    }

    function setProfile(id, undo = false) {
        if (id && id !== report?.active_profile)
            request("SetPowerProfile", [report.active_profile, id], undo)
    }

    Component.onCompleted: request("Power", [])
    Connections {
        target: page.Window.window
        function onActiveChanged() {
            if (page.Window.active) page.request("Power", [])
        }
    }
    Timer {
        interval: 15000
        repeat: true
        running: page.visible && page.Window.visibility !== Window.Minimized
        onTriggered: page.request("Power", [])
    }
    Timer { id: expire; interval: 8000; onTriggered: page.previous = "" }
    Shortcut {
        sequences: [StandardKey.Undo]
        readonly property var focused: page.Window.window?.activeFocusItem
        enabled: page.visible && !!page.previous && !page.pending
                 && !(focused instanceof TextInput) && !(focused instanceof TextEdit)
        onActivated: page.setProfile(page.previous, true)
    }

    RowLayout {
        Layout.fillWidth: true
        BodyText {
            muted: true
            text: page.pending === "Power" ? "Reading power settings…"
                : page.pending ? "Applying changes…"
                : "Balance performance and battery life with the system profile."
        }
        Action { text: "Refresh"; enabled: !page.pending; onClicked: page.request("Power", []) }
    }
    BodyText { visible: !!text; text: page.errorMessage; color: Lithic.amber }
    Panel {
        title: "Power mode"
        RowLayout {
            Layout.fillWidth: true
            DataRow {
                title: "System profile"
                detail: {
                    switch (page.report?.active_profile) {
                    case "power-saver": return "Reduces power use and peak speed."
                    case "balanced": return "Adjusts performance to demand."
                    case "performance": return "Favors speed and may use more power."
                    default: return page.pending ? "Reading profile…" : "The profile service is unavailable."
                    }
                }
            }
            Choice {
                visible: page.profiles.length > 0
                enabled: !page.pending
                Accessible.name: "Power profile"
                options: page.profiles.map(id => page.names[id])
                currentIndex: page.profiles.indexOf(page.report?.active_profile)
                onSelected: index => page.setProfile(page.profiles[index])
            }
        }
        RowLayout {
            visible: !!page.previous
            Layout.fillWidth: true
            BodyText { text: "Profile changed to " + (page.names[page.report?.active_profile] || "system default") }
            Action { text: "Undo"; enabled: !page.pending; onClicked: page.setProfile(page.previous, true) }
        }
        DataRow {
            title: "Processor"
            detail: manager.snapshot?.cpu.governor ? "Active governor · " + manager.snapshot.cpu.governor : "Governor unavailable"
            value: "CPU activity"
            interactive: true
            onClicked: manager.navigate("performance/cpu")
        }
        DataRow {
            visible: !!page.report?.aspm_supported
            title: "PCIe power saving"
            detail: "Power policy for idle devices"
            value: page.report?.aspm || ""
        }
        DataRow {
            title: "Graphics"
            detail: page.report?.graphics ? "Current mode · " + page.report.graphics
                                        : (manager.snapshot?.gpus || []).map(g => g.name).join(", ")
            value: "Graphics settings"
            interactive: true
            onClicked: manager.call("OpenSettings", ["graphics"])
        }
    }
    Panel {
        title: "Power source · " + (page.battery?.source === "ac" ? "AC power"
                                  : page.battery?.source === "battery" ? "Battery" : "Unknown")
        DataRow {
            title: page.battery?.batteryPercent == null ? "No battery reading"
                 : F.percent(page.battery.batteryPercent) + " · " + (page.battery.batteryStatus || "Battery")
            detail: [page.battery?.batteryPower == null ? "" : page.battery.batteryPower.toFixed(1) + " W draw",
                     page.battery?.timeToEmptySeconds == null ? "" : F.duration(page.battery.timeToEmptySeconds) + " left"]
                    .filter(Boolean).join(" · ")
            value: "Energy use"
            interactive: true
            onClicked: manager.navigate("performance/energy")
        }
        BladeProgress {
            visible: page.battery?.batteryPercent != null
            Layout.fillWidth: true
            value: (page.battery?.batteryPercent || 0) / 100
            Accessible.name: "Battery charge"
        }
        DataRow {
            readonly property bool hasHealth: page.battery?.batteryEnergyDesign > 0 && page.battery?.batteryEnergyFull != null
            visible: hasHealth || page.battery?.cycleCount != null
            title: "Battery health"
            detail: hasHealth ? F.percent(100 * page.battery.batteryEnergyFull / page.battery.batteryEnergyDesign)
                              + " of design capacity" : "Design capacity unavailable"
            value: page.battery?.cycleCount != null ? page.battery.cycleCount + " cycles" : ""
        }
        RowLayout {
            visible: !!page.report?.charge_limit_supported
            Layout.fillWidth: true
            DataRow {
                title: "Charge limit"
                detail: "Stopping at 80% helps preserve battery health when mostly plugged in."
            }
            Choice {
                enabled: !page.pending
                Accessible.name: "Charge limit"
                options: page.limits.map(n => n === 100 ? "Charge fully" : n + "%")
                currentIndex: page.limits.indexOf(page.report?.charge_limit)
                onSelected: index => {
                    if (page.limits[index] !== page.report.charge_limit)
                        page.request("SetChargeLimit", [page.limits[index]])
                }
            }
        }
        DataRow {
            title: "Power and sleep"
            detail: "Choose when the screen dims, locks and sleeps."
            value: "Power settings"
            interactive: true
            onClicked: manager.call("OpenSettings", ["power"])
        }
    }
}
