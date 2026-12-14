<script lang="ts">
  import { onMount } from "svelte";
  import { slide } from "svelte/transition";
  import { ChangeDisk, Disks, OpenFolder } from "../../../../wailsjs/go/main/App";
  import { EventsOn } from "../../../../wailsjs/runtime/runtime";
  import { main } from "../../../../wailsjs/go/models";
  import UsageBar from "../../components/UsageBar.svelte";
  import { unfold } from "../../motion";
  import { formatBytes, formatPercent } from "../performance/format";
  import DriveMap from "./DriveMap.svelte";
  import VolumeDialog, { type Task } from "./VolumeDialog.svelte";
  import { driveName, filesystems, regionKey, regionName } from "./drives";

  let {
    openResource,
    scan,
    inspect,
  }: { openResource: (id: string) => void; scan: (path: string) => void; inspect: (path: string) => void } = $props();

  let report = $state<main.DiskReport>();
  let error = $state("");
  let done = $state("");
  let running = $state<{ disk: string; text: string }>();
  let selected = $state<Record<string, string>>({});
  let dialog = $state<{ task: Task; disk: main.Disk; region: main.Region; opener: HTMLElement }>();
  let reading = false;

  async function refresh() {
    if (reading) return;
    reading = true;
    try {
      report = await Disks();
    } catch (e) {
      error = String(e);
    } finally {
      reading = false;
    }
  }
  onMount(() => {
    void refresh();
    return EventsOn("disks", refresh);
  });

  function current(disk: main.Disk): main.Region | undefined {
    return (
      disk.regions.find((r) => regionKey(disk, r) === selected[disk.id]) ??
      disk.regions.find((r) => r.mounts?.includes("/")) ??
      [...disk.regions].sort((a, b) => b.size - a.size)[0]
    );
  }

  const doing: Record<string, string> = {
    mount: "Opening",
    unmount: "Closing",
    eject: "Getting ready to remove",
    check: "Checking",
    repair: "Repairing",
    rename: "Renaming",
    letter: "Changing the letter of",
    resize: "Resizing",
    create: "Creating a volume on",
    format: "Formatting",
    delete: "Deleting",
    setup: "Erasing",
  };

  async function change(disk: main.Disk, region: main.Region | undefined, action: string, extra: Partial<main.DiskChange> = {}) {
    if (running) return;
    const subject = region && action !== "create" ? regionName(region) : driveName(disk);
    error = "";
    done = "";
    running = { disk: disk.id, text: doing[action] + " " + subject + "…" };
    // UDisks says how far a long change is, so ask it while one runs.
    const poll = window.setInterval(refresh, 700);
    try {
      await ChangeDisk(
        new main.DiskChange({
          action,
          disk: disk.id,
          id: region?.id ?? "",
          uuid: region?.uuid ?? "",
          offset: region?.offset ?? 0,
          size: region?.size ?? 0,
          target: 0,
          name: "",
          letter: "",
          fs: "",
          ...extra,
        }),
      );
      done = {
        eject: `${subject} can be unplugged now.`,
        check: `${subject} has no errors.`,
        repair: `${subject} is repaired.`,
        setup: `${subject} is empty. Create a volume in the unallocated space.`,
        delete: `${subject} is deleted. Its space is unallocated.`,
        create: `${extra.name || "The new volume"}${extra.letter ? ` (${extra.letter}:)` : ""} is ready.`,
      }[action] ?? "";
    } catch (e) {
      error = String(e);
    } finally {
      window.clearInterval(poll);
      await refresh();
      const now = report?.disks.find((d) => d.id === disk.id);
      if (now && region && action === "resize" && (extra.target ?? 0) < region.size) {
        // Freed space is what comes next, so it is already chosen.
        const freed = now.regions.find((r) => r.kind === "free" && r.offset > region.offset);
        if (freed && !error) {
          selected[disk.id] = regionKey(now, freed);
          done = formatBytes(freed.size) + " are unallocated now. Create a volume there, or leave it for later.";
        }
      }
      running = undefined;
    }
  }

  function apply(extra: Partial<main.DiskChange>) {
    const { disk, region, task } = dialog!;
    dialog = undefined;
    void change(disk, task === "setup" ? undefined : region, task, extra);
  }
  function open(task: Task, disk: main.Disk, region: main.Region, event: MouseEvent) {
    dialog = { task, disk, region, opener: event.currentTarget as HTMLElement };
  }
  const buses: Record<string, string> = { usb: "USB", nvme: "NVMe", image: "Disk image", "sd card": "SD card", sdio: "SD card" };
</script>

<div class="rule">
  <h2>Drives</h2>
  <small>{report ? report.disks.length + " connected" : ""}</small>
  <button class="l-plaque l-line" disabled={!!running} onclick={refresh}>Refresh</button>
</div>
{#if error}<p class="message" role="alert" transition:slide={unfold()}>{error}</p>{/if}
{#if done}<p class="done" role="status" transition:slide={unfold()}>{done}</p>{/if}

{#each report?.disks ?? [] as disk (disk.id)}
  {@const region = current(disk)}
  {@const busy = !!running}
  <section class="slab l-cut drive" aria-label={driveName(disk)} transition:slide={unfold()}>
    <div class="row">
      <div>
        <b>{driveName(disk)}</b>
        <small>
          {[
            buses[disk.bus] ?? disk.bus,
            disk.device,
            formatBytes(disk.size),
            disk.table ? disk.table.toUpperCase() : "No partition table",
            disk.readOnly ? "Read-only" : "",
          ]
            .filter(Boolean)
            .join(" · ")}
        </small>
      </div>
      <div class="controls">
        {#if disk.health === "failing"}
          <span class="failing">Failing. Back up now</span>
        {:else if disk.health === "good"}<span class="muted">Health good</span>{/if}
        {#if disk.bus !== "image"}
          <button class="l-plaque l-quiet" onclick={() => openResource("disk:" + disk.device)}>Activity <span class="ornament" aria-hidden="true">→</span></button>
        {/if}
        {#if !disk.system && !disk.readOnly}
          <button class="l-plaque l-quiet" disabled={busy} onclick={(e) => open("setup", disk, region!, e)}>
            Erase drive
          </button>
        {/if}
        {#if disk.canEject && !disk.system}
          <button class="l-plaque l-line" disabled={busy} onclick={() => change(disk, undefined, "eject")}>
            Safely remove
          </button>
        {/if}
      </div>
    </div>

    <DriveMap
      {disk}
      selected={region && regionKey(disk, region)}
      choose={(r) => (selected[disk.id] = regionKey(disk, r))}
    />

    {#if running?.disk === disk.id}
      <div class="working" role="status" transition:slide={unfold()}>
        <span>{running.text}</span>
        <div
          class="l-blade l-blade-progress"
          role="progressbar"
          aria-label={running.text}
          aria-busy="true"
          data-indeterminate={disk.job?.known ? undefined : "true"}
          style:--l-fraction={disk.job?.known ? disk.job.progress : undefined}
        ></div>
      </div>
    {/if}

    {#if region}
      {#key regionKey(disk, region)}
        <div class="detail">
          <div class="row">
            <div>
              <b>{regionName(region)}</b>
              <small>
                {region.kind === "free"
                  ? "Space that belongs to no volume. Create one here, or grow the volume before it."
                  : [
                      filesystems[region.fs]?.label ?? region.fs,
                      region.device,
                      region.mounts?.length ? "" : region.kind === "volume" ? "Not open" : "",
                      region.system ? "In use by Ryoku" : "",
                    ]
                      .filter(Boolean)
                      .join(" · ")}
              </small>
            </div>
            <div class="available">
              <strong class:low={region.used > 0 && region.available / region.size < 0.1}>
                {region.used ? formatBytes(region.available) + " free" : formatBytes(region.size)}
              </strong>
              {#if region.used}
                <small>{formatPercent((100 * region.used) / region.size)} of {formatBytes(region.size)} used</small>
              {/if}
            </div>
          </div>
          {#if region.used}
            <UsageBar label={"Used on " + regionName(region)} value={region.used} total={region.size} />
          {/if}
          <div class="controls actions">
            {#if region.kind === "free"}
              <button
                class="l-plaque l-gold"
                disabled={busy || disk.readOnly || !report?.filesystems?.length}
                onclick={(e) => open("create", disk, region, e)}
              >
                New volume
              </button>
            {:else}
              {@const path = region.mounts?.[0]}
              {#if path}
                <button class="l-plaque l-line" onclick={() => OpenFolder(path).catch((e) => (error = String(e)))}>
                  Open in Files <span class="ornament" aria-hidden="true">↗</span>
                </button>
                <button class="l-plaque l-line" onclick={() => scan(path)}>Find large files</button>
              {:else if region.kind === "volume"}
                <button class="l-plaque l-gold" disabled={busy} onclick={() => change(disk, region, "mount")}>
                  Open volume
                </button>
              {/if}
              {#if region.kind === "volume"}
                <button
                  class="l-plaque l-line"
                  disabled={busy || !!region.fixed || region.min >= region.size && region.max <= region.size}
                  onclick={(e) => open("resize", disk, region, e)}
                >
                  Resize
                </button>
              {/if}
              {#if !region.system && !disk.readOnly}
                {#if region.kind === "volume"}
                  <button class="l-plaque l-line" disabled={busy} onclick={(e) => open("letter", disk, region, e)}>
                    {region.letter ? "Change letter" : "Give it a letter"}
                  </button>
                  <button class="l-plaque l-line" disabled={busy} onclick={(e) => open("rename", disk, region, e)}>
                    Rename
                  </button>
                  {#if region.canCheck}
                    <button class="l-plaque l-line" disabled={busy} onclick={() => change(disk, region, "check")}>
                      Check for errors
                    </button>
                  {/if}
                  {#if path}
                    <button class="l-plaque l-line" disabled={busy} onclick={() => inspect(path)}>Apps using it</button>
                    <button class="l-plaque l-line" disabled={busy} onclick={() => change(disk, region, "unmount")}>
                      Close volume
                    </button>
                  {/if}
                {/if}
                {#if ["volume", "raw", "swap", "locked"].includes(region.kind)}
                  <button class="l-plaque l-danger-line" disabled={busy} onclick={(e) => open("format", disk, region, e)}>
                    Format
                  </button>
                  {#if disk.table}
                    <button class="l-plaque l-danger-line" disabled={busy} onclick={(e) => open("delete", disk, region, e)}>
                      Delete
                    </button>
                  {/if}
                {/if}
              {/if}
            {/if}
          </div>
          {#if region.kind !== "free" && region.fixed}
            <small class="muted note">{region.fixed}</small>
          {:else if region.kind === "volume" && region.min >= region.size && region.max <= region.size}
            <small class="muted note">It is as small as its files allow, and no unallocated space follows it.</small>
          {/if}
        </div>
      {/key}
    {/if}
  </section>
{:else}
  {#if !error}<p class="empty">{report ? "No drives found." : "Reading drives…"}</p>{/if}
{/each}

{#if dialog && report}
  {@const open = dialog}
  <VolumeDialog
    task={open.task}
    disk={open.disk}
    region={open.region}
    {report}
    opener={open.opener}
    {apply}
    cancel={() => (dialog = undefined)}
  />
{/if}

<style>
  .drive {
    margin-bottom: 13px;
    padding-bottom: 13px;
  }
  .row {
    flex-wrap: wrap;
  }
  .row > div:first-child {
    flex: 1 1 240px;
  }
  .detail {
    animation: section-in var(--ryo-move) var(--chisel);
  }
  .available {
    text-align: right;
  }
  strong {
    font: 500 18px/24px var(--ryo-ui);
  }
  .low,
  .failing {
    color: var(--lithic-jasper);
  }
  .actions {
    margin-top: 13px;
  }
  .note {
    margin-top: 8px;
  }
  .done {
    padding: 8px 13px;
    color: var(--ryo-ink);
  }
  .working {
    display: flex;
    align-items: center;
    gap: 13px;
    padding-block: 8px;
    color: var(--ryo-ink-muted);
  }
  .working .l-blade {
    flex: 1;
    min-width: 89px;
  }
</style>
