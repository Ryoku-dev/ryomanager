<script lang="ts">
  import { onMount } from "svelte";
  import { slide } from "svelte/transition";
  import { Blocked, Connections, UnblockAddress } from "../../../wailsjs/go/main/App";
  import type { main } from "../../../wailsjs/go/models";
  import Picker from "../components/Picker.svelte";
  import { panel, unfold } from "../motion";
  import ConnectionInspector from "./connections/ConnectionInspector.svelte";
  import { connectionKey, host, level } from "./connections/connections";

  let { inspect }: { inspect: (owner: main.Owner) => void } = $props();
  let list = $state.raw<main.Connection[]>([]);
  let blocked = $state<string[]>([]);
  let query = $state("");
  let show = $state("all");
  let selected = $state("");
  let reading = false;
  let loaded = $state(false);
  let error = $state("");

  const views = [
    { id: "all", label: "All connections" },
    { id: "flagged", label: "Needs attention" },
    { id: "internet", label: "Internet" },
    { id: "local network", label: "Local network" },
    { id: "open", label: "Open ports" },
    { id: "this computer", label: "This computer" },
  ];
  const rank = { alert: 0, notice: 1, "": 2 };
  const sorted = $derived([...list].sort((a, b) => rank[level(a)] - rank[level(b)]));
  const rows = $derived(
    sorted.filter(
      (c) =>
        (show === "all" || (show === "flagged" ? level(c) : c.reach === show)) &&
        [c.protocol, c.local, c.remote, c.state, c.owner?.name, String(c.owner?.pid ?? "")].some((v) =>
          v?.toLowerCase().includes(query.trim().toLowerCase()),
        ),
    ),
  );
  const alerts = $derived(list.filter((c) => level(c) === "alert"));
  const notices = $derived(list.filter((c) => level(c) === "notice"));
  const current = $derived(list.find((c) => connectionKey(c) === selected));

  async function refresh() {
    if (reading || document.hidden) return;
    reading = true;
    try {
      [list, blocked] = await Promise.all([Connections(), Blocked()]);
      error = "";
    } catch (e) {
      error = String(e);
    } finally {
      reading = false;
      loaded = true;
    }
  }
  async function unblock(address: string) {
    try {
      blocked = await UnblockAddress(address);
    } catch (e) {
      error = String(e);
    }
  }
  onMount(() => {
    void refresh();
    const timer = window.setInterval(refresh, 3000);
    return () => window.clearInterval(timer);
  });
</script>

<section class="page list-page">
  <header class="page-head">
    <div>
      <h1>Connections</h1>
      <p>Every program that talks to the network, checked as it happens.</p>
    </div>
  </header>
  {#if error}<p class="message" role="alert" transition:slide={unfold()}>{error}</p>{/if}
  {#if loaded}
    <div class="slab l-cut verdict" class:alarm={alerts.length} role="status">
      <div class="row">
        <div>
          {#if alerts.length}
            <b>{alerts.length === 1 ? "One connection looks" : alerts.length + " connections look"} suspicious</b>
            <small>{alerts[0].owner?.name ?? "A hidden program"}: {alerts[0].findings[0].text}</small>
          {:else if notices.length}
            <b>Nothing dangerous found</b>
            <small>{notices.length === 1 ? "One connection is" : notices.length + " connections are"} worth a look.</small>
          {:else}
            <b>Nothing suspicious found</b>
            <small>{list.length} connections checked.</small>
          {/if}
        </div>
        {#if alerts.length || notices.length}
          <button
            class="l-plaque l-line"
            class:l-danger-line={alerts.length}
            onclick={() => {
              show = "flagged";
              selected = connectionKey(alerts[0] ?? notices[0]);
            }}
          >
            Review
          </button>
        {/if}
      </div>
    </div>
  {/if}
  <div class="controls">
    <label class="l-search l-cut">
      <span class="l-glyph plain" aria-hidden="true">search</span>
      <input class="l-text-field" aria-label="Filter connections" placeholder="Program, address, port or PID" bind:value={query} />
    </label>
    <Picker label="Show" choices={views} value={show} choose={(id) => (show = id)} />
    <small>{rows.length} of {list.length}</small>
  </div>
  <div class="process-workspace work">
    <div class="l-cut process-table-shell">
      <div class="table-scroll l-scroll" role="list" aria-label="Connections">
        {#each rows as c (connectionKey(c))}
          {@const mark = level(c)}
          <div role="listitem" class="holder">
            <button
              class="line {mark}"
              class:selected={selected === connectionKey(c)}
              aria-pressed={selected === connectionKey(c)}
              onclick={() => (selected = selected === connectionKey(c) ? "" : connectionKey(c))}
            >
              <i aria-hidden="true"></i>
              <span class="who">
                <b>{c.owner?.name ?? "Another account’s program"}</b>
                <small>{mark ? c.findings[0].text : c.reach === "open" ? "Other devices can reach it" : c.state}</small>
              </span>
              <span class="where">
                {c.reach === "open" || c.state === "Listening" || c.state === "Bound" ? c.local : host(c.remote)}
                <small>{c.protocol} · {c.reach === "open" ? "open port" : c.reach}</small>
              </span>
            </button>
          </div>
        {:else}<p class="empty">{loaded ? "No matching connections." : "Reading connections…"}</p>{/each}
      </div>
    </div>
    {#if current}
      <aside class="l-cut process-inspector" transition:panel aria-label="Connection details">
        {#key selected}
          <ConnectionInspector
            connection={current}
            {blocked}
            {inspect}
            close={() => (selected = "")}
            changed={(list) => {
              blocked = list ?? blocked;
              void refresh();
            }}
          />
        {/key}
      </aside>
    {/if}
  </div>
  {#if blocked.length}
    <div class="blocked controls" transition:slide={unfold()}>
      <b>Blocked until restart</b>
      {#each blocked as address (address)}
        <button class="l-plaque l-line" aria-label={"Unblock " + address} onclick={() => unblock(address)}>
          {address}<span class="l-glyph" aria-hidden="true">close</span>
        </button>
      {/each}
    </div>
  {/if}
</section>

<style>
  .verdict {
    flex: none;
    margin-bottom: 13px;
    padding-block: 0;
  }
  .alarm.l-cut {
    --l-fill: color-mix(in srgb, var(--ryo-alert) 14%, var(--ryo-panel));
    --l-stroke: var(--ryo-alert);
  }
  .alarm b {
    color: var(--ryo-alert);
  }
  .work {
    margin-top: 13px;
  }
  .table-scroll {
    flex: 1;
  }
  .holder {
    content-visibility: auto;
    contain-intrinsic-size: auto 57px;
  }
  .holder + .holder {
    border-top: 1px solid var(--ryo-line-soft);
  }
  .line {
    position: relative;
    display: flex;
    align-items: center;
    gap: 21px;
    width: 100%;
    min-height: 56px;
    padding: 8px 21px;
    text-align: left;
  }
  .line > i {
    position: absolute;
    inset: 8px auto 8px 8px;
    width: 3px;
    background: transparent;
  }
  .who {
    flex: 1;
    min-width: 0;
  }
  .line b {
    display: block;
    font: 500 14px/20px var(--ryo-ui);
  }
  .line small {
    display: block;
    color: var(--ryo-ink-muted);
    font: 400 13px/18px var(--ryo-ui);
  }
  .who small {
    overflow: hidden;
    white-space: nowrap;
    text-overflow: ellipsis;
  }
  .where {
    flex: 0 1 44%;
    min-width: 0;
    overflow-wrap: anywhere;
    text-align: right;
    font: 400 12px/18px var(--ryo-mono);
  }
  .line.selected {
    background: var(--ryo-tint10);
  }
  .alert {
    background: color-mix(in srgb, var(--ryo-alert) 10%, transparent);
  }
  .alert.selected {
    background: color-mix(in srgb, var(--ryo-alert) 22%, transparent);
  }
  .alert > i {
    background: var(--ryo-alert);
  }
  .alert :is(b, .who small) {
    color: var(--ryo-alert);
  }
  .notice > i {
    background: var(--ryo-signal);
  }
  .notice .who small {
    color: var(--ryo-signal);
  }
  .blocked {
    padding-top: 13px;
  }
  .blocked b {
    font-weight: 500;
  }
  .blocked .l-glyph {
    margin-left: 8px;
    font-size: 16px;
  }
</style>
