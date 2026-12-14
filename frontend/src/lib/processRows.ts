import type { ProcessGroup, ProcessInfo } from "./types";

export interface ProcessRow {
  group: ProcessGroup;
  member: ProcessInfo;
  depth: number;
}

export function processRows(
  groups: ProcessGroup[],
  tree: boolean,
  matches: (member: ProcessInfo, group: ProcessGroup) => boolean,
  compare: (a: ProcessInfo, b: ProcessInfo) => number,
): ProcessRow[] {
  const all = groups.flatMap((group) => group.members.map((member) => ({ group, member, depth: 0 })));
  const ordered = (a: ProcessRow, b: ProcessRow) => compare(a.member, b.member) || a.member.pid - b.member.pid;
  const hits = all.filter((row) => matches(row.member, row.group));
  if (!tree) return hits.sort(ordered);

  const byPid = new Map(all.map((row) => [row.member.pid, row]));
  const included = new Set<ProcessRow>();
  for (const hit of hits) {
    // Include the parents of matches, even across application and service groups.
    let parent: ProcessRow | undefined = hit;
    while (parent && !included.has(parent)) {
      included.add(parent);
      parent = byPid.get(parent.member.parentPid ?? -1);
    }
  }

  const roots: ProcessRow[] = [];
  const children = new Map<number, ProcessRow[]>();
  for (const row of included) {
    const pid = row.member.parentPid;
    if (pid === null || !byPid.has(pid)) roots.push(row);
    else {
      if (!children.has(pid)) children.set(pid, []);
      children.get(pid)!.push(row);
    }
  }
  const result: ProcessRow[] = [];
  function walk(stack: ProcessRow[]) {
    while (stack.length) {
      const row = stack.pop()!;
      if (!included.delete(row)) continue;
      result.push(row);
      const next = children.get(row.member.pid);
      if (!next) continue;
      for (const child of next.sort(ordered).reverse()) {
        if (!included.has(child)) continue;
        child.depth = row.depth + 1;
        stack.push(child);
      }
    }
  }
  walk(roots.sort(ordered).reverse());
  // A snapshot can straddle process reparenting or PID reuse.
  for (const orphan of included) walk([orphan]);
  return result;
}
