<script lang="ts">
  import { glide } from "../motion";
  import ryokuMark from "../assets/ryoku-mark.png";
  import { pages, ordinal, type Page } from "../navigation";
  import type { Snapshot, History, ProcessGroup, ProcessRef } from "../types";
  import { formatPercent } from "../pages/performance/format";

  let {
    page,
    snapshot,
    history,
    navigate,
    inspect,
    updateReady,
  }: {
    page: Page;
    snapshot: Snapshot | null;
    history: History;
    navigate: (id: Page) => void;
    inspect: (key: string, member?: ProcessRef) => void;
    updateReady: boolean;
  } = $props();
  let search: HTMLInputElement;
  let query = $state("");
  const term = $derived(query.trim().toLowerCase());
  const matches = $derived(pages.filter((p) => (p.title + " " + p.terms).toLowerCase().includes(term)));
  const groups = $derived(
    term
      ? (snapshot?.groups ?? [])
          .filter(
            (g) =>
              g.name.toLowerCase().includes(term) ||
              g.members.some((m) => m.name.toLowerCase().includes(term) || String(m.pid) === term),
          )
          .slice(0, 8)
      : [],
  );
  const cells = $derived([...Array(60 - history.cpu.length).fill(null), ...history.cpu]);
  function summary(id: Page) {
    switch (id) {
      case "system":
        return snapshot?.system.os ?? "Hardware, uptime and current resource use.";
      case "performance":
        return snapshot
          ? "CPU " + formatPercent(snapshot.cpu.usage) + " · " + snapshot.cpu.logicalCpus + " logical processors."
          : "Inspect live resource graphs.";
      case "processes":
        return (snapshot?.processCount ?? 0) + " running processes. Inspect a task or change its priority.";
      case "history":
        return "Review recorded peaks, system events and daily hours awake.";
      case "connections":
        return "Inspect open sockets and the processes using them.";
      case "files":
        return "Choose a file or folder to find the processes using it.";
      case "services":
        return "Check loaded units and manage user services.";
      case "startup":
        return "Review the apps that run when you sign in.";
      case "storage":
        return "Check free space and find large folders or installed apps.";
      case "power":
        return snapshot?.energy.batteryPercent != null
          ? "Battery " +
              formatPercent(snapshot.energy.batteryPercent) +
              " · " +
              (snapshot.energy.batteryStatus ?? "Check power mode")
          : "Review power mode and device policies.";
      case "about":
        return updateReady ? "An update is available." : "Check version, updates and Ryoni commands.";
    }
  }
  const glyphs: Record<Page, string> = {
    system: "computer",
    performance: "monitoring",
    processes: "account_tree",
    history: "history",
    connections: "lan",
    files: "folder_open",
    services: "settings",
    startup: "rocket_launch",
    storage: "hard_drive",
    power: "bolt",
    about: "info",
  };
  function open(id: Page) {
    query = "";
    navigate(id);
  }
  function matchingProcess(group: ProcessGroup) {
    return group.members.find((m) => String(m.pid) === term);
  }
  function choose(group: ProcessGroup) {
    const member = matchingProcess(group);
    query = "";
    inspect(group.key, member ? { pid: member.pid, startTime: member.startTime } : undefined);
  }
  export function focusSearch() {
    search.focus();
    search.select();
  }
  export function back() {
    if (query) {
      query = "";
      search.focus();
      return true;
    }
    if (document.activeElement === search) {
      search.blur();
      return true;
    }
    return false;
  }
  export function reset() {
    query = "";
  }
</script>

<aside class="sidebar">
  <div class="brand">
    <span style:mask-image={"url(" + ryokuMark + ")"}></span>RyoManager <small class="gloss ornament" lang="ja">管理</small>
  </div>
  <label class="l-search l-cut">
    <span class="l-glyph" aria-hidden="true">search</span>
    <input
      class="l-text-field"
      bind:this={search}
      bind:value={query}
      placeholder="Search manager"
      aria-label="Search pages and processes"
      onkeydown={(e) => {
        if (e.key === "Enter" && term) {
          if (matches[0]) open(matches[0].id);
          else if (groups[0]) choose(groups[0]);
        }
      }}
    />
    {#if query}<button
        type="button"
        class="l-icon-plaque l-quiet l-small"
        data-l-search-clear
        aria-label="Clear search"
        onclick={() => {
          query = "";
          search.focus();
        }}
      >
        <span class="l-glyph" aria-hidden="true">close</span>
      </button>{:else}<kbd data-l-search-hint>/</kbd>{/if}
  </label>
  {#snippet destination(entry: (typeof pages)[number])}
    <button
      class="nav-row l-recipe-press"
      aria-keyshortcuts={entry.id === "about" ? "Alt+A" : "Alt+" + pages.indexOf(entry)}
      data-name={entry.title}
      data-peek={summary(entry.id)}
      data-glyph={glyphs[entry.id]}
      class:active={entry.id === page}
      aria-current={entry.id === page ? "page" : undefined}
      onclick={() => open(entry.id)}
    >
      <span class="ornament">{ordinal(pages.indexOf(entry))}</span>
      <span class="l-glyph plain" aria-hidden="true">{glyphs[entry.id]}</span><b>{entry.title}</b><i></i><small
        class="gloss ornament"
        lang="ja"
      >
        {entry.gloss}
      </small>
      {#if entry.id === "about" && updateReady}<em aria-label="Update available"></em>{/if}
    </button>
  {/snippet}
  <nav aria-label="Manager pages" use:glide={"button.active"}>
    {#each matches as entry (entry.id)}
      {#if term || entry.id !== "about"}{@render destination(entry)}{/if}
    {/each}
    {#if groups.length}
      <div class="index-label">Running processes</div>
      {#each groups as group (group.key)}
        {@const match = matchingProcess(group)}
        <button class="match" onclick={() => choose(group)}>
          <b>{match?.name ?? group.name}</b><small>{match?.pid ?? group.leaderPid}</small>
        </button>
      {/each}
    {:else if !matches.length}<p>No match. Try CPU, storage or a process ID.</p>{/if}
  </nav>
  {#if !term}
    <button class="activity" onclick={() => open("history")} aria-label="Open resource history">
      <span>
        CPU {snapshot ? formatPercent(snapshot.cpu.usage) : "…"} · MEM {snapshot?.memory.total
          ? formatPercent((100 * snapshot.memory.used) / snapshot.memory.total)
          : "…"} <small class="gloss ornament" lang="ja">稼働</small>
      </span>
      <span class="activity-grid" aria-hidden="true">
        {#each cells as cell}
          <i class:empty={cell === null} style:opacity={cell === null ? 1 : 0.25 + Math.min(1, cell / 100) * 0.75}></i>
        {/each}
      </span>
      <span>CPU · Last 60 samples</span>
    </button>
    <div class="about-nav">{@render destination(pages.find((p) => p.id === "about")!)}</div>
  {/if}
</aside>
