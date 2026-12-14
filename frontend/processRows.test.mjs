import { test } from "node:test";
import assert from "node:assert/strict";
import { processRows } from "./src/lib/processRows.ts";

const member = (pid, parentPid, cpu = 0) => ({ pid, parentPid, cpu });
const groups = [{ members: [member(1, 0), member(3, 1, 4)] }, { members: [member(2, 1, 3), member(4, 2, 9)] }];
const cpu = (a, b) => b.cpu - a.cpu;
const identity = ({ member, depth }) => [member.pid, depth];

test("tree orders siblings by CPU and keeps parents from other groups", () => {
  const rows = processRows(groups, true, () => true, cpu);
  assert.deepEqual(rows.map(identity), [
    [1, 0],
    [3, 1],
    [2, 1],
    [4, 2],
  ]);
  assert.deepEqual(processRows(groups, true, (p) => p.pid === 4, cpu).map(identity), [
    [1, 0],
    [2, 1],
    [4, 2],
  ]);
  assert.equal(rows[3].group, groups[1]);
});

test("list sorts globally and omits unmatched parents", () => {
  assert.deepEqual(processRows(groups, false, (p) => p.cpu > 3, cpu).map(identity), [
    [4, 0],
    [3, 0],
  ]);
});

test("missing and circular parent links still show each process once", () => {
  const rows = processRows(
    [{ members: [member(7, 8), member(8, 7), member(9, 9), member(10, 0)] }],
    true,
    () => true,
    cpu,
  );
  assert.deepEqual(
    rows.map((r) => r.member.pid).sort((a, b) => a - b),
    [7, 8, 9, 10],
  );
});
