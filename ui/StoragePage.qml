import QtQuick
import QtQuick.Layouts
import Lithic

ColumnLayout {
    id: page

    property string scanPath: ""
    readonly property var sections: ["drives", "folders", "apps"]
    readonly property int tab: Math.max(0, sections.indexOf(manager.subpage))
    spacing: 0

    Segmented {
        Layout.leftMargin: 24
        Layout.topMargin: 12
        accessibleName: "Storage view"
        model: ["Drives", "Folders", "Apps"]
        Binding on currentIndex { value: page.tab }
        onActivated: index => manager.navigate("storage/" + page.sections[index])
    }

    Loader {
        Layout.fillWidth: true
        Layout.fillHeight: true
        sourceComponent: [drives, folders, apps][page.tab]
    }

    Component {
        id: drives
        StorageDrives {
            onScanRequested: path => {
                page.scanPath = path
                manager.navigate("storage/folders")
            }
        }
    }

    Component {
        id: folders
        StorageFolders {
            Component.onCompleted: {
                if (page.scanPath) {
                    scan(page.scanPath)
                    page.scanPath = ""
                }
            }
        }
    }

    Component {
        id: apps
        StorageApps {}
    }
}
