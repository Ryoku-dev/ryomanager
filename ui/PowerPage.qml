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

    readonly property bool hasBattery: battery?.batteryPercent != null
    readonly property string source: battery?.source === "ac" ? "Plugged in"
                                     : battery?.source === "battery" ? "On battery" : "Power source unknown"
    readonly property string profile: names[report?.active_profile] || ""

    RowLayout {
        Layout.fillWidth: true
        spacing: LithicTokens.space.s3
        BodyText {
            typeRole: "proof"
            text: page.errorMessage || (page.pending && page.pending !== "Power" ? "Applying changes…"
                : page.report ? [page.profile, page.source].filter(Boolean).join(" · ") : "Reading power settings…")
            ink: page.errorMessage ? Lithic.jasper : Lithic.fg2
        }
        Plaque {
            visible: !!page.previous
            kind: "tonal"
            small: true
            glyph: "undo"
            text: "Undo"
            accessibleName: "Return to " + (page.names[page.previous] || "the previous profile")
            enabled: !page.pending
            onClicked: page.setProfile(page.previous, true)
        }
        Plaque {
            kind: "quiet"
            small: true
            glyph: "refresh"
            text: page.errorMessage ? "Retry" : "Refresh"
            enabled: !page.pending
            onClicked: page.request("Power", [])
        }
    }

    sectionItems: [
        {name: modeHeading.text, item: modeHeading},
        {name: batteryHeading.text, item: batteryHeading}
    ]
    SectionTitle { id: modeHeading; text: "Power mode"; index: 1; total: 2 }
    Panel {
        Column {
            Layout.fillWidth: true
            SettingRow {
                id: mode
                width: parent.width
                first: true
                title: "System profile"
                detail: {
                    switch (page.report?.active_profile) {
                    case "power-saver": return "Reduces power use and peak speed."
                    case "balanced": return "Adjusts performance to demand."
                    case "performance": return "Favors speed and may use more power."
                    default: return page.pending ? "Reading profile…" : "The profile service is unavailable."
                    }
                }
                stacked: profiles.visible && width < profiles.implicitWidth + Lithic.style.size.settingsChoiceMin
                Segmented {
                    id: profiles
                    visible: page.profiles.length > 0
                    enabled: !page.pending
                    width: mode.stacked ? parent.width : implicitWidth
                    accessibleName: "Power profile"
                    model: page.profiles.map(id => page.names[id])
                    readonly property int active: page.profiles.indexOf(page.report?.active_profile)
                    Binding on currentIndex { value: profiles.active }
                    onActivated: index => {
                        page.setProfile(page.profiles[index])
                        currentIndex = active
                    }
                }
            }
            SettingRow {
                width: parent.width
                title: "Processor"
                detail: manager.snapshot?.cpu.governor ? "Active governor · " + manager.snapshot.cpu.governor : "Governor unavailable"
                activatable: true
                onActivated: manager.navigate("performance/cpu")
                Plaque {
                    kind: "quiet"
                    small: true
                    glyph: "show_chart"
                    text: "CPU activity"
                    onClicked: manager.navigate("performance/cpu")
                }
            }
            SettingRow {
                visible: !!page.report?.aspm_supported
                width: parent.width
                title: "PCIe power saving"
                detail: "Power policy for idle devices"
                Label { typeRole: "proof"; text: page.report?.aspm || "" }
            }
            SettingRow {
                width: parent.width
                title: "Graphics"
                detail: page.report?.graphics ? "Current mode · " + page.report.graphics
                                              : (manager.snapshot?.gpus || []).map(g => g.name).join(", ")
                activatable: true
                onActivated: manager.call("OpenSettings", ["graphics"])
                Plaque {
                    kind: "quiet"
                    small: true
                    glyph: "open_in_new"
                    text: "Graphics settings"
                    onClicked: manager.call("OpenSettings", ["graphics"])
                }
            }
        }
    }
    SectionTitle { id: batteryHeading; text: page.hasBattery ? "Battery and charging" : "Power source"; index: 2; total: 2 }
    Panel {
        Column {
            Layout.fillWidth: true
            SettingRow {
                width: parent.width
                first: true
                title: page.hasBattery ? F.percent(page.battery.batteryPercent) + " · " + (page.battery.batteryStatus || "Battery")
                                       : page.source
                // plugged in above the limit, the battery waits rather than charging or draining to it
                readonly property int limit: page.report?.charge_limit || 100
                readonly property bool held: page.battery?.source === "ac" && limit < 100 && page.battery?.batteryPercent > limit
                detail: held ? "Above the " + limit + "% limit, so it charges again once it drops below"
                    : page.hasBattery
                    ? [page.battery?.batteryPower == null ? "" : page.battery.batteryPower.toFixed(1) + " W draw",
                       page.battery?.timeToEmptySeconds == null ? "" : F.duration(page.battery.timeToEmptySeconds) + " left"]
                       .filter(Boolean).join(" · ") : "No battery reading"
                activatable: true
                onActivated: manager.navigate("performance/energy")
                Plaque {
                    kind: "quiet"
                    small: true
                    glyph: "bolt"
                    text: "Energy use"
                    onClicked: manager.navigate("performance/energy")
                }
            }
            BladeProgress {
                visible: page.hasBattery
                width: parent.width
                value: (page.battery?.batteryPercent || 0) / 100
                Accessible.name: "Battery charge"
            }
            SettingRow {
                width: parent.width
                readonly property bool hasHealth: page.battery?.batteryEnergyDesign > 0 && page.battery?.batteryEnergyFull != null
                visible: hasHealth || page.battery?.cycleCount != null
                title: "Battery health"
                detail: hasHealth ? F.percent(100 * page.battery.batteryEnergyFull / page.battery.batteryEnergyDesign)
                                  + " of design capacity" : "Design capacity unavailable"
                Label {
                    typeRole: "proof"
                    numeric: true
                    text: page.battery?.cycleCount != null ? page.battery.cycleCount + " cycles" : ""
                }
            }
            SettingRow {
                id: charge
                visible: !!page.report?.charge_limit_supported
                width: parent.width
                stacked: segments.visible && width < segments.implicitWidth + Lithic.style.size.settingsChoiceMin
                title: "Charge limit"
                detail: "Stopping at 80% helps preserve battery health when mostly plugged in."
                function select(index) {
                    if (page.limits[index] !== page.report.charge_limit)
                        page.request("SetChargeLimit", [page.limits[index]])
                }
                Segmented {
                    id: segments
                    visible: page.limits.length <= 5 && charge.width >= implicitWidth
                    width: charge.stacked ? parent.width : implicitWidth
                    enabled: !page.pending
                    accessibleName: "Charge limit"
                    model: page.limits.map(n => n + "%")
                    readonly property int active: page.limits.indexOf(page.report?.charge_limit)
                    Binding on currentIndex { value: segments.active }
                    onActivated: index => {
                        charge.select(index)
                        currentIndex = active
                    }
                }
                Choice {
                    visible: !segments.visible
                    enabled: !page.pending
                    Accessible.name: "Charge limit"
                    options: page.limits.map(n => n === 100 ? "Charge fully" : n + "%")
                    currentIndex: segments.active
                    onSelected: index => charge.select(index)
                }
            }
            SettingRow {
                width: parent.width
                title: "Power and sleep"
                detail: "Choose when the screen dims, locks and sleeps."
                activatable: true
                onActivated: manager.call("OpenSettings", ["power"])
                Plaque {
                    kind: "quiet"
                    small: true
                    glyph: "open_in_new"
                    text: "Power settings"
                    onClicked: manager.call("OpenSettings", ["power"])
                }
            }
        }
    }
}
