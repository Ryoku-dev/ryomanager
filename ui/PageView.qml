import QtQuick
import QtQuick.Layouts
import Lithic

Flickable {
    id: view
    default property alias contents: form.data
    // Pages with scrollable sections expose their actual heading items to the sidebar.
    property var sectionItems: []
    property int requestedSection: -1
    readonly property int sectionAt: {
        if (!sectionItems.length) return -1
        if (requestedSection >= 0 && requestedSection < sectionItems.length) return requestedSection
        if (contentY <= 0) return 0
        if (atYEnd) return sectionItems.length - 1
        for (let i = sectionItems.length - 1; i >= 0; --i)
            if (sectionItems[i].item.y <= contentY + 1) return i
        return 0
    }
    function jumpTo(index) {
        if (!sectionItems[index]) return
        cancelFlick()
        contentY = Math.max(0, Math.min(contentHeight - height, sectionItems[index].item.y))
        requestedSection = index
    }
    onContentYChanged: requestedSection = -1
    onSectionItemsChanged: requestedSection = -1
    contentHeight: form.implicitHeight + 40
    contentWidth: width
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ColumnLayout {
        id: form
        x: 24
        y: 12
        width: Math.max(1, view.width - 48)
        spacing: Lithic.style.size.slabTitleGap
    }
    ScrollRail {
        parent: view
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        flickable: view
    }
}
