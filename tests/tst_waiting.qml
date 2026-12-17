import QtQuick
import QtTest
import Lithic
import "../ui" as Manager

// a wait shows nothing at first, then the style's Working with its words, and goes at once
TestCase {
    name: "Waiting"
    when: windowShown
    Component { id: waiting; Manager.Waiting { width: 300; text: "Reading services…" } }
    function test_appearsLateAndLeavesAtOnce() {
        const wait = createTemporaryObject(waiting, this)
        wait.active = true
        verify(!wait.showing, "a quick read flashed the indicator")
        tryCompare(wait, "showing", true, Lithic.style.id === "adwaita" ? 4000 : 2000)
        wait.active = false
        verify(!wait.showing)
        wait.active = true
        verify(!wait.showing, "a second read showed the indicator at once")
    }
}
