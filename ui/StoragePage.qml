import QtQuick

Loader {
    id: page

    property string scanPath: ""
    readonly property var sections: ["drives", "folders", "apps"]
    readonly property int tab: Math.max(0, sections.indexOf(manager.subpage))
    readonly property Flickable flickable: item as Flickable
    sourceComponent: [drives, folders, apps][page.tab]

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
