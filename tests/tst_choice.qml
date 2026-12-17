import QtQuick
import QtTest
import QtQuick.Templates as T
import Lithic
import "../ui" as Manager

// The app draws with Qt's software renderer, where a shader effect draws nothing: a menu
// clipped through one opened as an empty box. Picking the option already shown also scrolled
// Processes back to the top, so it must not count as a choice.
TestCase {
    id: testCase
    name: "Choice"
    when: windowShown

    Component {
        id: host
        Window {
            width: 400
            height: 400
            visible: true
            color: Lithic.bg
            property alias choice: choice
            readonly property Item overlay: T.Overlay.overlay
            // a page already shows the menu's type, as the app's do; a bare window loads it late
            Label { y: 300; typeRole: "label"; text: "Group processes" }
            Manager.Choice {
                id: choice
                x: 40
                y: 40
                width: 200
                options: ["One", "Two", "Three"]
                currentIndex: 0
            }
        }
    }
    SignalSpy { id: spy; signalName: "selected" }

    function labelled(item, text) {
        if (item.text === text && item.visible && typeof item.contentWidth === "number") return item
        for (const child of item.children) {
            const found = labelled(child, text)
            if (found) return found
        }
        return null
    }

    // a label in the open menu, which lives in the window's overlay
    function option(window, text) {
        return labelled(window.overlay, text)
    }

    function openMenu(window) {
        // a click in the first frames placed the menu before it knew its size
        wait(200)
        mouseClick(window.choice, 20, window.choice.height / 2)
        tryVerify(() => option(window, "Two") !== null, 2000, "the menu never opened")
        // wait out each style's opening motion
        wait(600)
        return option(window, "Two")
    }

    function test_menuDrawsItsOptions() {
        const window = createTemporaryObject(host, testCase)
        tryCompare(window, "active", true)
        const label = openMenu(window)
        const image = grabImage(window.overlay)
        const scale = image.width / window.overlay.width
        const at = label.mapToItem(window.overlay, 0, 0)
        // the menu's own fill, just before the label
        const fill = String(image.pixel(Math.round((at.x - 6) * scale), Math.round((at.y + label.height / 2) * scale)))
        let inked = 0
        for (let x = at.x; x < at.x + label.width; ++x)
            for (let y = at.y; y < at.y + label.height; y += 2)
                if (String(image.pixel(Math.round(x * scale), Math.round(y * scale))) !== fill) ++inked
        verify(inked > 10, "the open menu shows no text: " + inked + " inked pixels")
    }

    function test_pickingTheShownOptionChangesNothing() {
        const window = createTemporaryObject(host, testCase)
        tryCompare(window, "active", true)
        spy.clear()
        spy.target = window.choice
        openMenu(window)
        mouseClick(option(window, "One"))
        tryVerify(() => !option(window, "Two"), 2000, "the menu stayed open")
        compare(spy.count, 0, "the option already shown counted as a new choice")
        openMenu(window)
        mouseClick(option(window, "Two"))
        tryCompare(spy, "count", 1)
        compare(spy.signalArguments[0][0], 1)
    }
}
