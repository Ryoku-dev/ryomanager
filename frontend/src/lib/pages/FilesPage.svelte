<script lang="ts">
  import { onMount } from "svelte";
  import { ChoosePath, FileUsers } from "../../../wailsjs/go/main/App";
  import type { main } from "../../../wailsjs/go/models";

  let { inspect, initialPath }: { initialPath: string; inspect: (owner: main.Owner) => void } = $props();
  let path = $state("");
  let searched = $state("");
  let owners = $state<main.Owner[]>([]);
  let busy = $state(false);
  let error = $state("");
  onMount(() => {
    if (initialPath) {
      path = initialPath;
      void search();
    }
  });
  async function search(folder?: boolean) {
    if (busy) return;
    busy = true;
    error = "";
    try {
      if (folder !== undefined) {
        const selected = await ChoosePath(folder);
        if (!selected) return;
        path = selected;
      }
      searched = "";
      const target = path;
      owners = await FileUsers(target);
      searched = target;
    } catch (e) {
      error = String(e);
    } finally {
      busy = false;
    }
  }
</script>

<section class="page reading">
  <header class="page-head">
    <div>
      <h1>Open files</h1>
      <p>Find processes that have a file open, run it, or work inside a folder.</p>
    </div>
  </header>
  <form
    class="controls"
    onsubmit={(e) => {
      e.preventDefault();
      void search();
    }}
  >
    <label class="l-field-control l-cut">
      <input class="l-text-field" aria-label="Absolute path" placeholder="Enter an absolute path" bind:value={path} />
    </label>
    <button type="button" class="l-plaque l-line" disabled={busy} onclick={() => search(false)}>Choose file</button>
    <button type="button" class="l-plaque l-line" disabled={busy} onclick={() => search(true)}>Choose folder</button>
    <button class="l-plaque l-gold" disabled={busy || !path}>{busy ? "Looking…" : "Find processes"}</button>
  </form>
  {#if error}<p class="message" role="alert">{error}</p>{/if}
  {#if searched}
    <div class="rule">
      <h2>Processes</h2>
      <small>{owners.length} visible</small>
    </div>
    <code>{searched}</code>
    <div class="slab l-cut">
      {#each owners as owner}
        <div class="row">
          <div><b>{owner.name}</b><small>PID {owner.pid}</small></div>
          <button class="l-plaque l-line" onclick={() => inspect(owner)}>Inspect <span class="ornament" aria-hidden="true">→</span></button>
        </div>
      {:else}<p class="empty">No visible process has this path open.</p>{/each}
    </div>
  {/if}
  <p class="muted">Results are limited to processes this account can inspect. A file may still be mapped in memory.</p>
</section>

<style>
  .l-field-control {
    flex: 1;
    min-width: 240px;
  }
  code {
    overflow-wrap: anywhere;
  }
  .slab,
  .muted {
    margin-top: 13px;
  }
</style>
