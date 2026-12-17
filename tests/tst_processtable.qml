import QtQuick
import QtTest
import "../ui/ProcessTable.js" as Table

TestCase {
    name: "ProcessTable"

    function process(pid, parentPid, name, cpu) {
        return {pid, parentPid, name, cpu, startTime: 1234, windows: []}
    }
    function group(key, members) {
        return {key, members, name: key, category: "apps", leaderPid: members[0].pid, windows: []}
    }
    function test_treeIncludesParentsAcrossGroups() {
        const root = group("parent", [process(40, 1, "session", 1)])
        const child = group("worker", [process(42, 40, "editor", 7), process(43, 42, "renderer", 2)])
        const result = Table.project([child, root], 3, "renderer", "cpu", true, [], [])
        compare(result.rows.map(row => row.member.pid), [40, 42, 43])
        compare(result.rows.map(row => row.depth), [0, 1, 2])
    }
    function test_cyclicSnapshotVisitsEachProcessOnce() {
        const cycle = group("app", [process(2, 3, "a", 1), process(3, 2, "b", 2)])
        const result = Table.project([cycle], 3, "", "cpu", true, [], [])
        compare(result.rows.map(row => row.member.pid).sort(), [2, 3])
    }
    function test_searchFindsWindowAndExpandsGroup() {
        const child = process(31, 30, "engine", 2)
        child.windows = [{title: "Open document"}]
        const app = group("editor", [process(30, 1, "editor", 3), child])
        const result = Table.project([app], 0, "document", "pid", false, [], ["apps"])
        compare(result.count, 1)
        compare(result.rows.map(row => row.id), ["s:apps", "g:editor", "p:30:1234", "p:31:1234"])
    }
    function test_pidReuseChangesIdentity() {
        const before = process(21, 1, "first", 0)
        const after = process(21, 1, "second", 0)
        after.startTime++
        verify(Table.identity(null, before) !== Table.identity(null, after))
    }
    function test_sortMissingReadingsAndGroupSwap() {
        const a = process(45, 1, "a", 5)
        const b = process(46, 1, "b", 4)
        b.diskRead = 0
        const app = group("app", [a, b])
        const sorted = Table.project([app], 2, "", "disk", true, [], [])
        compare(sorted.rows.map(row => row.member.pid), [46, 45])
        compare(Table.value({group: app}, "swap"), null)
        b.swap = 100
        compare(Table.value({group: app}, "swap"), 100)
    }
    // rows held under the pointer keep their order; a new row stays beside the one it followed
    function test_holdOrderKeepsRowsStill() {
        const rows = [{id: "c"}, {id: "new"}, {id: "a"}, {id: "b"}]
        compare(Table.holdOrder(rows, ["a", "b", "c"]).map(r => r.id), ["a", "b", "c", "new"])
        compare(Table.holdOrder([{id: "b"}, {id: "a"}], ["a", "b"]).map(r => r.id), ["a", "b"])
    }
}
