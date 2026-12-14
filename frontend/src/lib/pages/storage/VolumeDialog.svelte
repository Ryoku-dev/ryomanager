<script lang="ts" module>
  export type Task = "create" | "resize" | "rename" | "letter" | "format" | "delete" | "setup";
</script>

<script lang="ts">
  import { untrack } from "svelte";
  import { main } from "../../../../wailsjs/go/models";
  import Confirm from "../../components/Confirm.svelte";
  import Field from "../../components/Field.svelte";
  import Picker from "../../components/Picker.svelte";
  import Slider from "../../components/Slider.svelte";
  import { formatBytes } from "../performance/format";
  import DriveMap from "./DriveMap.svelte";
  import { driveName, filesystems, GiB, MiB, regionName } from "./drives";

  let {
    task,
    disk,
    region,
    report,
    opener,
    apply,
    cancel,
  }: {
    task: Task;
    disk: main.Disk;
    region: main.Region;
    report: main.DiskReport;
    opener?: HTMLElement;
    apply: (change: Partial<main.DiskChange>) => void;
    cancel: () => void;
  } = $props();

  // The dialog keeps the volume it was opened for, even when the drive list refreshes behind it.
  const start = untrack(() => ({ task, disk, region, report }));
  const min = start.task === "create" ? 64 * MiB : start.region.min;
  const max = start.task === "create" ? start.region.size : start.region.max;
  let name = $state(start.task === "rename" || start.task === "format" ? start.region.label : "");
  let letter = $state(start.region.letter || (start.task === "create" || start.task === "letter" ? (start.report.letters[0] ?? "") : ""));
  let fs = $state(
    [start.task === "format" ? start.region.fs : "", ...(start.disk.removable ? ["exfat", "ext4"] : ["ext4", "btrfs"])].find((id) => start.report.filesystems.includes(id)) ??
      start.report.filesystems[0],
  );
  let size = $state(start.region.size);
  let typedSize = $state(gigabytes(start.region.size));

  function gigabytes(bytes: number) {
    return String(Number((bytes / GiB).toFixed(2)));
  }
  function slide(bytes: number) {
    // The last stretch of the slider always means "all of it".
    size = bytes > max - 2 * MiB ? max : Math.max(min, Math.floor(bytes / MiB) * MiB);
    typedSize = gigabytes(size);
  }
  function type() {
    const wanted = Number(typedSize.replace(",", ".")) * GiB;
    if (Number.isFinite(wanted)) slide(Math.min(max, wanted));
    else typedSize = gigabytes(size);
  }
  const letters = [
    { id: "", label: "No letter" },
    ...[...new Set([start.region.letter, ...start.report.letters].filter(Boolean))]
      .sort()
      .map((id) => ({ id, label: id + ":" })),
  ];
  const types = start.report.filesystems.map((id) => ({ id, label: filesystems[id]?.label ?? id }));
  const limit = $derived(filesystems[task === "rename" ? start.region.fs : fs]?.name ?? 16);
  const nameError = $derived(
    /[/\\]/.test(name)
      ? "Leave out slashes"
      : new TextEncoder().encode(name.trim()).length > limit
        ? `At most ${limit} characters for this file system`
        : "",
  );
  const shown = $derived(regionName(start.region));
  const delta = $derived(size - start.region.size);

  // What the drive will look like, drawn by the same map as the page.
  const preview = $derived.by(() => {
    const regions: main.Region[] = [];
    let left = 0;
    for (const r of start.disk.regions) {
      if (r === start.region) {
        regions.push(
          new main.Region({
            ...r,
            size,
            label: start.task === "create" ? name.trim() : r.label,
            letter: start.task === "create" ? letter : r.letter,
            fs: start.task === "create" ? fs : r.fs,
            kind: "volume",
          }),
        );
        left = r.size - size;
      } else if (left !== 0 && r.kind === "free") {
        if (r.size + left > MiB) regions.push(new main.Region({ ...r, offset: r.offset - left, size: r.size + left }));
        left = 0;
      } else {
        if (left > MiB) regions.push(new main.Region({ kind: "free", offset: r.offset - left, size: left }));
        left = 0;
        regions.push(r);
      }
    }
    if (left > MiB) regions.push(new main.Region({ kind: "free", offset: Number.MAX_SAFE_INTEGER, size: left }));
    return new main.Disk({ ...start.disk, regions });
  });

  const words = $derived(
    {
      create: {
        title: "New volume",
        detail:
          (start.disk.table ? "" : "This drive has no partition table yet, so one is added first. ") +
          "The volume is formatted, named and opened for you.",
        action: "Create volume",
      },
      resize: {
        title: "Resize " + shown,
        detail:
          delta < 0
            ? `Frees ${formatBytes(-delta)} as unallocated space.`
            : delta > 0
              ? `Adds ${formatBytes(delta)} from the unallocated space beside it.`
              : start.region.max > start.region.size
                ? "Drag to free space, or to take in the unallocated space beside it."
                : "Drag to free space. Growing needs unallocated space right after this volume.",
        action: "Resize",
      },
      rename: { title: "Rename " + shown, detail: "The new name shows in Files and here.", action: "Rename" },
      letter: {
        title: "Drive letter for " + shown,
        detail: "A volume with a letter opens at /mnt/ and its letter, and is there again after every restart.",
        action: "Set letter",
      },
      format: {
        title: "Format " + shown + "?",
        detail: "Everything on this volume is erased, and it cannot be undone.",
        action: "Format",
      },
      delete: {
        title: "Delete " + shown + "?",
        detail: `Everything on it is erased, and its ${formatBytes(start.region.size)} become unallocated space. It cannot be undone.`,
        action: "Delete volume",
      },
      setup: {
        title: "Erase " + driveName(start.disk) + "?",
        detail: "Every volume on this drive is erased, and all of it becomes unallocated space. It cannot be undone.",
        action: "Erase drive",
      },
    }[task],
  );
  const loses = $derived(["format", "delete", "setup"].includes(task));
  const changed = $derived(task !== "resize" || Math.abs(delta) >= MiB);
</script>

<Confirm
  {opener}
  title={words.title}
  detail={words.detail}
  action={words.action}
  danger={loses}
  ready={!nameError && changed}
  requiredName={loses ? (task === "setup" ? driveName(start.disk) : start.region.label || start.region.device) : ""}
  accept={() => apply({ name: name.trim(), letter, fs, target: size })}
  {cancel}
>
  {#if task === "resize" || task === "create"}
    <div class="size">
      <DriveMap disk={preview} />
      <div class="pair">
        <Slider
          label="Volume size"
          min={min}
          {max}
          step={MiB}
          text={formatBytes(size)}
          bind:value={() => size, slide}
        />
        <div class="number"><Field label="Size in GB" inputmode="decimal" bind:value={typedSize} change={type} /></div>
      </div>
      <small>
        {formatBytes(min)} at least{task === "resize" && start.region.used
          ? ", so the files on it still fit"
          : ""}. {formatBytes(max)} at most.
      </small>
      {#if task === "resize" && start.region.offline}
        <small>The volume is closed while it changes. Save your work on it and close its files first.</small>
      {/if}
      {#if task === "resize" && start.region.system}
        <small>Ryoku keeps running while this happens. Keep the computer plugged in, and back up what matters.</small>
      {/if}
    </div>
  {/if}
  {#if ["create", "rename", "format"].includes(task)}
    <Field label="Name" placeholder="Games" error={nameError} bind:value={name} />
  {/if}
  {#if ["create", "letter", "format"].includes(task)}
    <div class="choice">
      <span>Drive letter</span>
      <Picker label="Drive letter" choices={letters} value={letter} choose={(id) => (letter = id)} />
    </div>
  {/if}
  {#if task === "create" || task === "format"}
    <div class="choice">
      <span>File system<small>{filesystems[fs]?.help ?? ""}</small></span>
      <Picker label="File system" choices={types} value={fs} choose={(id) => (fs = id)} />
    </div>
  {/if}
</Confirm>

<style>
  .size {
    display: grid;
    gap: 8px;
  }
  .pair {
    display: flex;
    align-items: end;
    gap: 21px;
  }
  .number {
    flex: 0 0 110px;
  }
  small {
    display: block;
    color: var(--ryo-ink-muted);
    font: 400 13px/18px var(--ryo-ui);
  }
  .choice {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    gap: 8px 21px;
  }
  .choice > span {
    flex: 1 1 160px;
    color: var(--ryo-ink);
  }
</style>
