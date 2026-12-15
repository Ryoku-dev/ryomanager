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
            onClicked: startup.save(startup.undo.method, startup.undo.args)
        }
        Action {
            text: "Refresh"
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
        id: section
        required property bool variable
        required property var items
        enabled: !startup.busy
        visible: !!startup.report?.editable
        RowLayout {
            Layout.fillWidth: true
            BodyText { typeRole: "group"; text: section.variable ? "Environment variables" : "Start at sign-in" }
            Action {
                text: section.variable ? "Add variable" : "Add app"
                primary: true
                onClicked: editor.begin(section.variable, section.items.length, null)
            }
        }
        BodyText { visible: !section.items.length; muted: true; text: section.variable ? "No variables set." : "No commands added." }
        Repeater {
            model: section.items
            RowLayout {
                id: line
                required property int index
                required property var modelData
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    BodyText {
                        text: section.variable ? line.modelData.key
                            : startup.choices.find(c => c.command === line.modelData)?.name || line.modelData
                    }
                    BodyText {
                        text: section.variable ? line.modelData.value : line.modelData
                        visible: section.variable || startup.choices.some(c => c.command === line.modelData)
                        typeRole: "detail"
                    }
                }
                Action { text: "Edit"; onClicked: editor.begin(section.variable, line.index, line.modelData) }
                Action { text: "Remove"; danger: true; onClicked: startup.update(section.variable, line.index) }
            }
        }
    }
    StartupList { variable: false; items: startup.report?.commands || [] }
    Panel {
        title: "Autostart entries"
        BodyText { visible: !startup.report?.entries?.length; muted: true; text: "No autostart entries found." }
        Repeater {
            model: startup.report?.entries || []
            RowLayout {
                id: entry
                required property var modelData
                Layout.fillWidth: true
                ColumnLayout {
                    BodyText { text: entry.modelData.name || entry.modelData.file }
                    BodyText {
                        typeRole: "detail"
                        text: entry.modelData.source + "  ·  " + (entry.modelData.foreign ? "Another desktop" : entry.modelData.file)
                    }
                }
                Action {
                    text: entry.modelData.enabled ? "Disable" : "Enable"
                    visible: !entry.modelData.foreign
                    enabled: !startup.busy
                    onClicked: startup.save("SetAutostart", [entry.modelData.file, !entry.modelData.enabled],
                                            {method:"SetAutostart", args:[entry.modelData.file, entry.modelData.enabled]})
                }
            }
        }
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
            Repeater {
                model: editor.variable || !editor.input ? [] : startup.choices.filter(
                    c => c.name.toLowerCase().includes(editor.input.toLowerCase()) && c.command !== editor.input).slice(0, 3)
                DataRow {
                    required property var modelData
                    title: modelData.name.slice(0, 28)
                    value: modelData.command.slice(0, 24)
                    interactive: true
                    onClicked: nameField.text = modelData.command
                }
            }
        }
    }
}
