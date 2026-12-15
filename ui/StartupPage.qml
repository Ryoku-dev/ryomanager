import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQ
import Lithic

PageView {
    id: startup
    property var report: null
    property var choices: []
    property bool busy: false
    property var undo: null
    function fail(error) {
        busy = false
        manager.notify(error)
    }
    function load() {
        busy = true
        manager.call("StartupApps", [], result => {
            report = result
            busy = false
        }, fail)
    }
    function save(method, args, previous) {
        busy = true
        manager.call(method, args, () => {
            undo = previous || null
            load()
        }, fail)
    }
    function update(variable, index, item) {
        const before = (variable ? report.variables : report.commands) || []
        const after = before.slice()
        const method = variable ? "SaveVariables" : "SaveStartupCommands"
        if (item === undefined) after.splice(index, 1)
        else after[index] = item
        save(method, [before, after], {method, args:[after, before]})
    }
    Component.onCompleted: {
        load()
        manager.call("LaunchChoices", [], result => choices = result || [])
    }

    sectionItems: [
        {name: commands.text, item: commands},
        {name: autostart.text, item: autostart},
        {name: variables.text, item: variables}
    ].filter(s => s.item.visible)

    RowLayout {
        Layout.fillWidth: true
        BodyText {
            text: startup.busy ? "Reading startup settings…" : "Changes take effect when you next sign in."
            muted: true
        }
        Action {
            visible: !!startup.undo
            enabled: !startup.busy
            text: "Undo"
            glyph: "undo"
            onClicked: startup.save(startup.undo.method, startup.undo.args)
        }
        Action {
            text: "Refresh"
            kind: "quiet"
            glyph: "refresh"
            enabled: !startup.busy
            onClicked: { startup.undo = null; startup.load() }
        }
    }
    BodyText {
        visible: !!startup.report && !startup.report.editable
        text: "Ryoku startup commands and environment variables are unavailable in this session."
        muted: true
    }

    component StartupList: Panel {
        id: block
        required property bool variable
        required property var items
        enabled: !startup.busy
        visible: !!startup.report?.editable
        spacingInside: 0
        Repeater {
            model: block.items
            SettingRow {
                id: line
                required property int index
                required property var modelData
                readonly property string appName: block.variable ? "" : startup.choices.find(c => c.command === modelData)?.name || ""
                Layout.fillWidth: true
                first: index === 0
                title: block.variable ? modelData.key : appName || modelData
                detail: block.variable ? modelData.value : appName ? modelData : ""
                Action {
                    text: "Edit"
                    kind: "quiet"
                    glyph: "edit"
                    accessibleName: "Edit " + line.title
                    onClicked: editor.begin(block.variable, line.index, line.modelData)
                }
                Action {
                    text: "Remove"
                    kind: "quiet"
                    glyph: "delete"
                    accessibleName: "Remove " + line.title
                    onClicked: startup.update(block.variable, line.index)
                }
            }
        }
        SettingRow {
            Layout.fillWidth: true
            first: !block.items.length
            title: block.variable ? "New variable" : "New startup app"
            detail: block.variable ? "Set a value for apps in your next session." : "Start an app or run a command at sign-in."
            Action {
                text: block.variable ? "Add variable" : "Add app"
                glyph: "add"
                onClicked: editor.begin(block.variable, block.items.length, null)
            }
        }
    }
    SectionTitle {
        id: commands
        visible: !!startup.report?.editable
        text: "Start at sign-in"
        index: 1
        total: 3
    }
    StartupList { variable: false; items: startup.report?.commands || [] }

    SectionTitle {
        id: autostart
        text: "Autostart entries"
        index: startup.report?.editable ? 2 : 1
        total: startup.report?.editable ? 3 : 1
    }
    Panel {
        spacingInside: 0
        BodyText { visible: !startup.busy && !startup.report?.entries?.length; muted: true; text: "No autostart entries found." }
        Repeater {
            model: startup.report?.entries || []
            SettingRow {
                id: entry
                required property var modelData
                required property int index
                first: index === 0
                Layout.fillWidth: true
                title: modelData.name || modelData.file
                detail: modelData.source + "  ·  " + (modelData.foreign ? "Another desktop" : modelData.file)
                Toggle {
                    visible: !entry.modelData.foreign
                    enabled: !startup.busy
                    Accessible.name: entry.title
                    checked: entry.modelData.enabled
                    // The saved state wins even if a write is refused.
                    checkable: false
                    onClicked: startup.save("SetAutostart", [entry.modelData.file, !entry.modelData.enabled],
                                            {method:"SetAutostart", args:[entry.modelData.file, entry.modelData.enabled]})
                }
            }
        }
    }
    SectionTitle {
        id: variables
        visible: !!startup.report?.editable
        text: "Environment variables"
        index: 3
        total: 3
    }
    StartupList { variable: true; items: startup.report?.variables || [] }

    Dialog {
        id: editor
        parent: QQ.Overlay.overlay
        property bool variable: false
        property int position: 0
        readonly property string input: nameField.text.trim()
        function begin(isVariable, index, item) {
            variable = isVariable
            position = index
            title = (item === null ? "Add " : "Edit ") + (variable ? "variable" : "startup app")
            nameField.text = variable ? item?.key || "" : item || ""
            valueField.text = variable ? item?.value || "" : ""
            open()
        }
        onOpened: nameField.forceActiveFocus()
        actions: [{text:"Cancel"}, {text:"Save", kind:"gold", enabled:variable ? /^[A-Za-z_]\w*$/.test(input) : !!input}]
        onActionTriggered: i => {
            if (i === 1) startup.update(variable, position, variable ? {key:input, value:valueField.text} : input)
        }
        ColumnLayout {
            width: parent.width
            spacing: 10
            Field { id: nameField; label: editor.variable ? "Variable name" : "App or command" }
            BodyText {
                visible: editor.variable
                text: "Every application can read this variable after you sign in. Keep passwords and keys out of it."
            }
            Field { id: valueField; visible: editor.variable; label: "Value" }
            ColumnLayout {
                Layout.fillWidth: true
                visible: suggestions.count > 0
                spacing: Lithic.style.look.engraved ? 10 : Lithic.style.size.settingsRowGap
                Repeater {
                    id: suggestions
                    model: editor.variable || !editor.input ? [] : startup.choices.filter(
                        c => c.name.toLowerCase().includes(editor.input.toLowerCase()) && c.command !== editor.input).slice(0, 3)
                    DataRow {
                        required property var modelData
                        required property int index
                        first: index === 0
                        last: index === suggestions.count - 1
                        title: modelData.name.slice(0, 28)
                        value: modelData.command.slice(0, 24)
                        interactive: true
                        onClicked: nameField.text = modelData.command
                    }
                }
            }
        }
    }
}
