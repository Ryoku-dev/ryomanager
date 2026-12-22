import QtQuick
import QtTest
import "../ui/Apps.js" as Apps

TestCase {
    name: "Apps"

    readonly property var list: [
        {name: "Firefox", package: "firefox", source: "pacman", kind: "app", bytes: 300e6, summary: "Fast, private web browser"},
        {name: "Firefox Nightly", package: "org.mozilla.nightly", source: "flatpak", kind: "app", bytes: 900e6, summary: ""},
        {name: "bat", package: "bat", source: "cargo", kind: "tool", bytes: 5e6, summary: "A cat clone with wings"},
        {name: "@biomejs/biome", package: "@biomejs/biome", source: "npm", kind: "tool", bytes: 0, summary: "Format and lint web code"},
        {name: "libfirefox", package: "libfirefox", source: "pacman", kind: "system", bytes: 1e9, summary: ""},
        {name: "Ryotunes", package: "ryotunes", source: "Ryoku", kind: "ryoku", bytes: 9e6, summary: "Music", update: true}
    ]
    function names(view) {
        return Apps.groups(Apps.matches(list, view.query || ""), view, app => app.bytes)
            .map(group => [group.title].concat(group.rows.map(row => row.app.name)))
    }

    function test_everythingLeavesOutPartsOfTheSystem() {
        compare(names({}), [["Made for Ryoku", "Ryotunes"], ["Apps", "Firefox Nightly", "Firefox"],
                            ["Tools and packages", "bat", "@biomejs/biome"]])
        compare(names({kind: "system"}), [["", "libfirefox"]])
        compare(names({kind: "updates"}), [["", "Ryotunes"]])
        compare(names({source: "cargo"}), [["Tools and packages", "bat"]])
        compare(names({bySize: true, byName: true})[0], ["100 MiB to 1 GiB", "Firefox", "Firefox Nightly"])
        compare(names({bySize: true}).pop(), ["Size unknown", "@biomejs/biome"])
    }
    function test_search() {
        // the name itself first although it is smaller, parts of the system last although larger
        compare(names({query: "firefox"}), [["", "Firefox", "Firefox Nightly", "libfirefox"]])
        compare(names({query: "web browser"}), [["", "Firefox"]])
        compare(names({query: "biome js"}), [["", "@biomejs/biome"]])
        compare(names({query: "crates.io"}), [["", "bat"]])
        compare(names({query: "flathub"}), [["", "Firefox Nightly"]])
        for (const typo of ["firefx", "firefoxx", "fierfox", "firafox"])
            compare(names({query: typo})[0][1], "Firefox Nightly", typo)
        compare(names({query: "zzz"}), [])
        compare(names({query: "cat"}), [["", "bat"]])
    }
    function test_filtersAndPlaces() {
        compare(Apps.filters(list).map(option => option.id + option.count), ["5", "ryoku1", "app2", "tool2", "system1", "updates1"])
        compare(Apps.filters(list.slice(0, 2)).map(option => option.id), ["", "app"])
        compare(Apps.places(list).slice(0, 2).map(option => option.label), ["Anywhere", "Your system (pacman)"])
    }
    function test_warning() {
        verify(Apps.warning(list[0], []).includes("everyone on this computer"))
        verify(Apps.warning(list[2], []).includes("crates.io (cargo)"))
        const files = Array.from({length: 8}, (_, i) => "/home/me/file" + i)
        const text = Apps.warning({name: "Thing", source: "local"}, files)
        verify(text.includes("/home/me/file5") && !text.includes("/home/me/file6") && text.endsWith("and 2 more"))
        verify(!text.includes("files stay"))
    }
}
