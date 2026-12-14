<script lang="ts">
  import { onDestroy, onMount } from "svelte";
  import { slide } from "svelte/transition";
  import {
    CancelScan,
    ChoosePath,
    EmptyTrash,
    OpenFolder,
    OpenScan,
    ScanFolder,
    Trash,
    TrashItem,
  } from "../../../../wailsjs/go/main/App";
  import { EventsOn } from "../../../../wailsjs/runtime/runtime";
  import type { main } from "../../../../wailsjs/go/models";
  import Confirm from "../../components/Confirm.svelte";
  import Segments from "../../components/Segments.svelte";
  import { unfold } from "../../motion";
  import { formatBytes, formatNumber, formatPercent } from "../performance/format";

  let { inspect, initialPath = "" }: { inspect: (path: string) => void; initialPath?: string } = $props();
  type Row = { path: string; name: string; note: string; bytes: number; folder: boolean; canTrash: boolean };

  let report = $state.raw<main.FolderReport>();
  let trash = $state<main.TrashReport>();
  let progress = $state<{ id: string; files: number; bytes: number; path: string }>();
  let view = $state<"folders" | "files">("folders");
  let request = "";
  let busy = $state(false);
  let working = $state("");
  let pending = $state<{ row?: Row; opener: HTMLElement }>();
  let error = $state("");
  let done = $state("");

  const day = (ms: number) => new Date(ms).toLocaleDateString(undefined, { dateStyle: "medium" });
  const join = (folder: string, name: string) => (folder === "/" ? "" : folder) + "/" + name;
  const rows = $derived.by((): Row[] => {
    if (!report) return [];
    if (view === "files")
      return report.largest.map((f) => ({
        path: f.path,
        name: f.path.slice(f.path.lastIndexOf("/") + 1),
        note: f.path.slice(0, f.path.lastIndexOf("/")) + " · changed " + day(f.modified),
        bytes: f.bytes,
        folder: false,
        canTrash: f.canTrash,
      }));
    return report.items.map((i) => ({
      path: join(report!.path, i.name),
      name: i.name,
      note:
        (i.directory ? formatNumber(i.files) + " files" : "File, changed " + day(i.modified)) +
        (i.skipped ? " · " + formatNumber(i.skipped) + " unreadable" : ""),
      bytes: i.bytes,
      folder: i.directory,
      canTrash: i.canTrash,
    }));
  });
  const largest = $derived(Math.max(1, ...rows.map((r) => r.bytes)));
  const trail = $derived.by(() => {
    if (!report) return [];
    const steps = [{ path: report.root, name: report.root === "/" ? "This computer" : report.root }];
    const rest = report.path.slice(report.root.length).split("/").filter(Boolean);
    for (const name of rest) steps.push({ path: join(steps.at(-1)!.path, name), name });
    return steps;
  });

  async function measureTrash() {
    trash = await Trash().catch(() => undefined);
  }
  onMount(() => {
    void measureTrash();
    if (initialPath) void scan(initialPath);
    return EventsOn("scan", (next) => {
      if (next.id === request) progress = next;
    });
  });
  onDestroy(cancel);

  function cancel() {
    const id = request;
    request = "";
    if (busy) done = "The scan was stopped.";
    busy = false;
    if (id) void CancelScan(id);
  }
  async function scan(path: string) {
    if (busy || working) return;
    const id = String(performance.now());
    request = id;
    busy = true;
    error = done = "";
    progress = report = undefined;
    view = "folders";
    try {
      const reply = await ScanFolder(id, path);
      if (request === id) report = reply;
    } catch (e) {
      if (request === id) error = String(e);
    } finally {
      if (request === id) busy = false;
    }
  }
  async function open(path: string) {
    error = "";
    try {
      report = await OpenScan(request, path);
      view = "folders";
    } catch (e) {
      error = String(e);
    }
  }
  async function choose() {
    try {
      const folder = await ChoosePath(true);
      if (folder) await scan(folder);
    } catch (e) {
      error = String(e);
    }
  }
  async function accept() {
    const row = pending?.row;
    pending = undefined;
    error = done = "";
    working = row ? "Moving " + row.name + " to Trash…" : "Emptying Trash…";
    try {
      if (row) {
        await TrashItem(request, row.path);
        done = row.name + " is in Trash. Empty Trash to free its space.";
      } else {
        const freed = trash?.bytes ?? 0;
        await EmptyTrash();
        done = formatBytes(freed) + " freed.";
      }
      const keep = view;
      if (row && report) report = await OpenScan(request, report.path);
      view = keep;
    } catch (e) {
      error = String(e);
    } finally {
      working = "";
      void measureTrash();
    }
  }
</script>

<div class="rule"><h2>Folder usage</h2></div>
<div class="controls">
  <button class="l-plaque l-gold" disabled={busy || !!working} onclick={() => scan("")}>Scan home</button>
  <button class="l-plaque l-line" disabled={busy || !!working} onclick={() => scan("/")}>Scan this computer</button>
  <button class="l-plaque l-line" disabled={busy || !!working} onclick={choose}>Choose folder</button>
  {#if busy}<button class="l-plaque l-line" onclick={cancel}>Stop</button>{/if}
</div>

{#if busy || working}
  <div class="working" role="status" transition:slide={unfold()}>
    <span>
      {working ||
        (progress
          ? `${formatNumber(progress.files)} files, ${formatBytes(progress.bytes)} so far`
          : "Reading folders…")}
    </span>
    <div
      class="l-blade l-blade-progress"
      role="progressbar"
      aria-label={working || "Measuring folders"}
      aria-busy="true"
      data-indeterminate="true"
    ></div>
    <small class="muted path">{busy ? (progress?.path ?? "") : ""}</small>
  </div>
{/if}
{#if done}<p class="done" role="status" transition:slide={unfold()}>{done}</p>{/if}
{#if error}<p class="message" role="alert" transition:slide={unfold()}>{error}</p>{/if}

{#if trash && trash.items}
  <div class="slab l-cut trash" transition:slide={unfold()}>
    <div class="row">
      <div>
        <b>Trash</b>
        <small>{formatBytes(trash.bytes)} in {formatNumber(trash.items)} {trash.items === 1 ? "item" : "items"}</small>
      </div>
      <button
        class="l-plaque l-line"
        disabled={busy || !!working}
        onclick={(e) => (pending = { opener: e.currentTarget })}
      >
        Empty Trash
      </button>
    </div>
  </div>
{/if}

{#if report}
  {@const current = report}
  <div class="rule">
    <h2>{formatBytes(current.bytes)}</h2>
    <small>{formatNumber(current.files)} files · {current.seconds.toFixed(1)} s</small>
    <button class="l-plaque l-line" disabled={busy || !!working} onclick={() => scan(current.root)}>Scan again</button>
  </div>
  <div class="place">
    <nav class="controls" aria-label="Folder">
      {#each trail as step, i (step.path)}
        {#if i}<span class="muted" aria-hidden="true">/</span>{/if}
        <button class="step" aria-current={i === trail.length - 1 ? "page" : undefined} onclick={() => open(step.path)}>
          {step.name}
        </button>
      {/each}
    </nav>
    <div class="controls">
      {#if trail.length > 1}
        <button class="l-plaque l-quiet" data-back onclick={() => open(trail.at(-2)!.path)}><span class="ornament" aria-hidden="true">←</span> Back</button>
      {/if}
      <button class="l-plaque l-quiet" onclick={() => OpenFolder(current.path).catch((e) => (error = String(e)))}>
        Open in Files <span class="ornament" aria-hidden="true">↗</span>
      </button>
      {#if current.path === current.root && current.largest.length}
        <Segments
          label="Sort by"
          choices={[
            { id: "folders", label: "Folders" },
            { id: "files", label: "Largest files" },
          ]}
          value={view}
          choose={(id) => (view = id)}
        />
      {/if}
    </div>
  </div>

  {#if current.volume && current.path === current.root}
    <p class="note">
      The volume reports {formatBytes(current.volume)} in use. {current.bytes > current.volume
        ? "Files add up to more than that because compression and shared copies save space."
        : "The rest is snapshots, file system records and folders only the administrator can read."}
    </p>
  {/if}
  {#key current.path + view}
    <div class="l-cut list-body items" role="list">
      {#each rows as row (row.path)}
        <div class="item" role="listitem">
          <i style:width={(100 * row.bytes) / largest + "%"}></i>
          {#if row.folder}
            <button class="open" onclick={() => open(row.path)}>
              <b>{row.name} <span class="ornament" aria-hidden="true">→</span></b><small class="muted">{row.note}</small>
            </button>
          {:else}
            <div class="open"><b>{row.name}</b><small class="muted path">{row.note}</small></div>
          {/if}
          <div class="size">
            <b>{formatBytes(row.bytes)}</b>
            <small class="muted">{formatPercent((100 * row.bytes) / Math.max(1, current.bytes))}</small>
          </div>
          <div class="acts">
            <button class="act" onclick={() => inspect(row.path)}>In use by</button>
            {#if row.canTrash}
              <button
                class="act"
                disabled={busy || !!working}
                aria-label={"Move " + row.name + " to Trash"}
                onclick={(e) => (pending = { row, opener: e.currentTarget })}
              >
                Trash
              </button>
            {/if}
          </div>
        </div>
      {:else}<p class="empty">No readable files or folders here.</p>{/each}
    </div>
  {/key}
  {#if view === "folders" && current.entries > current.items.length}
    <p class="note">The {current.items.length} largest of {formatNumber(current.entries)} are listed.</p>
  {/if}
  {#if current.skipped}
    <p class="note">{formatNumber(current.skipped)} folders or files could not be read by your account.</p>
  {/if}
{:else if !busy}
  <p class="note">
    Scans read sizes only. They stay on this file system, count hard links once and leave snapshots out.
  </p>
{/if}

{#if pending}
  {@const row = pending.row}
  <Confirm
    opener={pending.opener}
    title={row ? "Move " + row.name + " to Trash?" : "Empty Trash?"}
    detail={row
      ? `${row.path} and its ${formatBytes(row.bytes)} can be restored from Trash until you empty it.`
      : `${formatBytes(trash?.bytes ?? 0)} are deleted for good.`}
    action={row ? "Move to Trash" : "Empty Trash"}
    {accept}
    cancel={() => (pending = undefined)}
  />
{/if}

<style>
  .note {
    margin-block: 13px;
  }
  .working {
    display: grid;
    gap: 8px;
    padding-block: 13px;
  }
  .path {
    overflow: hidden;
    white-space: nowrap;
    text-overflow: ellipsis;
    min-height: 18px;
  }
  .done {
    padding-block: 13px;
    color: var(--ryo-ink);
  }
  .trash {
    margin-top: 13px;
    padding-block: 0;
  }
  .place {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    gap: 8px 21px;
  }
  .place nav {
    gap: 4px;
    min-width: 0;
  }
  .step {
    padding: 4px 8px;
    color: var(--ryo-ink-muted);
    overflow-wrap: anywhere;
    text-align: left;
  }
  .step[aria-current] {
    color: var(--ryo-ink);
    font-weight: 500;
  }
  .items {
    animation: section-in var(--ryo-move) var(--chisel);
  }
  .item {
    position: relative;
    display: flex;
    align-items: center;
    gap: 13px;
    padding-inline: 13px;
    content-visibility: auto;
    contain-intrinsic-size: auto 57px;
    isolation: isolate;
  }
  .item + .item {
    border-top: 1px solid var(--ryo-line-soft);
  }
  .item > i {
    position: absolute;
    inset: 0 auto 0 0;
    z-index: -1;
    background: var(--ryo-tint10);
  }
  .open {
    flex: 1;
    min-width: 0;
    padding: 8px;
    text-align: left;
  }
  .open b,
  .size b {
    display: block;
    font: 500 14px/20px var(--ryo-ui);
    overflow-wrap: anywhere;
  }
  .open b span {
    color: var(--ryo-ink-muted);
  }
  .size {
    text-align: right;
    white-space: nowrap;
  }
  .acts {
    display: flex;
    flex: 0 0 144px;
    gap: 4px;
  }
  .act {
    min-height: 32px;
    padding-inline: 8px;
    color: var(--ryo-ink-muted);
    font: 500 13px/16px var(--ryo-ui);
  }
</style>
