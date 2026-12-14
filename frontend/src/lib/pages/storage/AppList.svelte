<script lang="ts">
  import { onMount } from "svelte";
  import { slide } from "svelte/transition";
  import {
    AppData,
    AppJob,
    AppNeeds,
    Applications,
    CancelAppChange,
    ChangeApp,
    ClearAppCache,
  } from "../../../../wailsjs/go/main/App";
  import { EventsOn } from "../../../../wailsjs/runtime/runtime";
  import type { main } from "../../../../wailsjs/go/models";
  import Confirm from "../../components/Confirm.svelte";
  import Picker from "../../components/Picker.svelte";
  import SettingsLink from "../../components/SettingsLink.svelte";
  import { unfold } from "../../motion";
  import { formatBytes, formatNumber } from "../performance/format";

  type Verb = "remove" | "clear";
  let apps = $state.raw<main.AppInventory>();
  let uses = $state.raw(new Map<string, main.AppUse>());
  let job = $state<main.AppJob>();
  let error = $state("");
  let done = $state("");
  let busy = $state(true);
  let source = $state("");
  let query = $state("");
  let open = $state("");
  let needs = $state<string[]>([]);
  let dialog = $state<{ app: main.InstalledApp; verb: Verb; opener: HTMLElement }>();

  const total = (app: main.InstalledApp) => app.bytes + (uses.get(app.key)?.data ?? 0) + (uses.get(app.key)?.cache ?? 0);
  const sources = $derived([
    { id: "", label: "All sources" },
    { id: "update", label: "Updates" },
    ...[...new Set(apps?.apps.map((a) => a.source))].sort().map((id) => ({ id, label: id })),
  ]);
  const matching = $derived(
    (apps?.apps ?? [])
      .filter(
        (a) =>
          (!source || source === a.source || (source === "update" && a.update)) &&
          (a.name + " " + a.package).toLowerCase().includes(query.toLowerCase().trim()),
      )
      .sort((a, b) => total(b) - total(a)),
  );
  const largest = $derived(matching.length ? Math.max(1, total(matching[0])) : 1);
  const cached = $derived([...uses.values()].reduce((sum, use) => sum + use.cache, 0));

  async function refresh() {
    busy = true;
    try {
      apps = await Applications();
      if (!sources.some((s) => s.id === source)) source = "";
      uses = new Map((await AppData()).map((use) => [use.key, use]));
    } catch (e) {
      error = String(e);
    } finally {
      busy = false;
    }
  }
  onMount(() => {
    void refresh();
    void AppJob().then((running) => (job = running ?? undefined));
    return EventsOn("app-job", (next) => (job = next ?? undefined));
  });

  async function ask(app: main.InstalledApp, verb: Verb, opener: HTMLElement) {
    error = done = "";
    needs = verb === "remove" ? await AppNeeds(app.key).catch(() => []) : [];
    if (needs.length) {
      error = `${needs.join(", ")} ${needs.length === 1 ? "needs" : "need"} ${app.name}. Remove ${needs.length === 1 ? "it" : "them"} first.`;
      return;
    }
    dialog = { app, verb, opener };
  }
  async function change(app: main.InstalledApp, verb: Verb) {
    dialog = undefined;
    try {
      if (verb === "clear") await ClearAppCache(app.key);
      else await ChangeApp(app.key, verb);
      done = {
        remove: app.name + " is removed. Its settings and files stay in your home folder.",
        clear: app.name + " has an empty cache.",
      }[verb];
    } catch (e) {
      error = String(e);
    }
    await refresh();
  }
  const verbs: Record<string, string> = { remove: "Removing" };
</script>

<div class="rule">
  <h2>Apps</h2>
  <small>
    {apps ? `${formatNumber(apps.count)} installed · ${formatBytes(apps.total)}` : ""}{cached
      ? " · " + formatBytes(cached) + " cache"
      : ""}
  </small>
  <button class="l-plaque l-line" disabled={busy || !!job} onclick={refresh}>Refresh</button>
</div>
{#if job}
  <div class="slab l-cut working" role="status" transition:slide={unfold()}>
    <div class="row">
      <div>
        <b>{verbs[job.verb]} {job.name}</b>
        <small>{job.step || "Waiting for the package manager…"}</small>
      </div>
      <button class="l-plaque l-line" onclick={() => CancelAppChange()}>Cancel</button>
    </div>
    <div
      class="l-blade l-blade-progress"
      role="progressbar"
      aria-label={verbs[job.verb] + " " + job.name}
      aria-busy="true"
      data-indeterminate={job.total ? undefined : "true"}
      style:--l-fraction={job.total ? job.done / job.total : undefined}
    ></div>
  </div>
{/if}
{#if error}<p class="message" role="alert" transition:slide={unfold()}>{error}</p>{/if}
{#if done}<p class="done" role="status" transition:slide={unfold()}>{done}</p>{/if}
{#if busy && !apps}
  <p class="note" role="status">Reading installed apps…</p>
  <div
    class="l-blade l-blade-progress"
    role="progressbar"
    aria-label="Reading apps"
    aria-busy="true"
    data-indeterminate="true"
  ></div>
{/if}

{#if apps}
  <div class="controls">
    <label class="l-search l-cut">
      <span class="l-glyph plain" aria-hidden="true">search</span>
      <input class="l-text-field" aria-label="Search apps" placeholder="Search by app or package" bind:value={query} />
    </label>
    <Picker label="Show" choices={sources} value={source} choose={(id) => (source = id)} />
  </div>
  {#if apps.partial}
    <p class="note" role="status">Only one of the two app lists answered, so some apps may be missing.</p>
  {/if}
  <div class="l-cut list-body" role="list">
    {#each matching as app (app.key)}
      {@const use = uses.get(app.key)}
      <div role="listitem" class="app">
        <button class="line" aria-expanded={open === app.key} onclick={() => (open = open === app.key ? "" : app.key)}>
          <span class="name"><b>{app.name}</b><small class="muted">{app.package && app.package !== app.name ? app.package : app.source}</small></span>
          <span class="state">{app.update ? "Update ready" : ""}</span>
          <span class="bar"><i style:width={(100 * total(app)) / largest + "%"}></i></span>
          <span class="size">{total(app) ? formatBytes(total(app)) : "Unknown"}</span>
          <span class="l-glyph" aria-hidden="true">expand_more</span>
        </button>
        {#if open === app.key}
          <div class="more" transition:slide={unfold()}>
            {#if app.summary}<p>{app.summary}</p>{/if}
            <div class="specs">
              <span>Source <b>{app.source}</b></span>
              <span>Version <b>{app.version || "Unknown"}</b></span>
              <span>App <b>{app.bytes ? formatBytes(app.bytes) : "Unknown"}</b></span>
              {#if use?.data}<span>Your data <b>{formatBytes(use.data)}</b></span>{/if}
              {#if use?.cache}<span>Cache <b>{formatBytes(use.cache)}</b></span>{/if}
            </div>
            <div class="controls">
              {#if use?.cache}
                <button class="l-plaque l-line" disabled={!!job} onclick={(e) => ask(app, "clear", e.currentTarget)}>
                  Clear cache
                </button>
              {/if}
              {#if app.source === "Ryoku"}
                <SettingsLink page="ryoku-apps" label={app.update ? "Update in Settings" : "Manage in Settings"} />
              {:else if app.canRemove}
                <button
                  class="l-plaque l-danger-line"
                  disabled={!!job}
                  onclick={(e) => ask(app, "remove", e.currentTarget)}
                >
                  Remove
                </button>
              {:else}<small class="muted">Part of the desktop, or not from a package manager.</small>{/if}
            </div>
          </div>
        {/if}
      </div>
    {:else}<p class="empty">No matching apps.</p>{/each}
  </div>

  <div class="slab l-cut own">
    <div class="row">
      <div><b>Ryoku's own apps</b><small>Install, update or remove them in Ryoku Settings.</small></div>
      <SettingsLink page="ryoku-apps" label="Open Ryoku apps" />
    </div>
  </div>
{/if}

{#if dialog}
  {@const { app, verb, opener } = dialog}
  <Confirm
    {opener}
    title={verb === "clear" ? `Clear the cache of ${app.name}?` : `Remove ${app.name}?`}
    detail={verb === "clear"
      ? `${formatBytes(uses.get(app.key)?.cache ?? 0)} are deleted. Close ${app.name} first. It downloads or builds them again when needed.`
      : `${app.name} is uninstalled for everyone on this computer. Your settings and files for it stay.`}
    action={verb === "clear" ? "Clear cache" : "Remove"}
    accept={() => change(app, verb)}
    cancel={() => (dialog = undefined)}
  />
{/if}

<style>
  .l-search {
    flex: 1 1 210px;
  }
  .note,
  .done {
    margin-block: 13px;
  }
  .done {
    color: var(--ryo-ink);
  }
  .working {
    margin-bottom: 13px;
    padding-bottom: 21px;
  }
  .own {
    margin-top: 21px;
  }
  .app {
    content-visibility: auto;
    contain-intrinsic-size: auto 57px;
  }
  .app + .app {
    border-top: 1px solid var(--ryo-line-soft);
  }
  .line {
    display: grid;
    grid-template-columns: minmax(0, 1fr) auto 18% 88px 20px;
    align-items: center;
    gap: 13px;
    width: 100%;
    padding: 8px 21px;
    text-align: left;
  }
  .name b {
    display: block;
    font: 500 14px/20px var(--ryo-ui);
    overflow-wrap: anywhere;
  }
  .state {
    color: var(--ryo-signal);
    font: 400 13px/18px var(--ryo-ui);
  }
  .size {
    text-align: right;
  }
  .bar {
    height: 4px;
    background: var(--ryo-tint5);
  }
  .bar i {
    display: block;
    height: 100%;
    background: var(--ryo-signal);
    transition: width var(--lithic-motion-navigate) var(--chisel);
  }
  .l-glyph {
    font-size: 18px;
    color: var(--ryo-ink-muted);
    transition: rotate var(--lithic-motion-select) var(--chisel);
  }
  [aria-expanded="true"] .l-glyph {
    rotate: 180deg;
  }
  .more {
    padding: 4px 21px 21px;
  }
  .more .controls {
    margin-top: 13px;
  }
</style>
