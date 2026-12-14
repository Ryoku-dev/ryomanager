<script lang="ts">
  import { onMount } from "svelte";
  import SettingsLink from "../components/SettingsLink.svelte";
  import Plate from "../components/Plate.svelte";
  import { check, updates } from "../updates.svelte";
  let status = $derived(updates.status);
  let busy = $derived(Boolean(updates.pending));
  let message = $derived.by(() => {
    if (updates.pending) return updates.pending;
    if (updates.error) return updates.error;
    if (!status) return "";
    if (!status.installed) return "RyoManager is not installed through the Ryoku package manager.";
    if (!status.latest) return "No repository version is available. Check again when you are online.";
    if (updates.cancelled) return "Update cancelled. Package " + status.latest + " is still available.";
    if (status.update) return "Package " + status.latest + " is available.";
    if (updates.installed) return "Installed " + updates.installed + ". Reopen the packaged app to use it.";
    return "The installed package is up to date. Repository version " + status.latest + ".";
  });
  onMount(() => {
    if (!updates.status) void check();
  });
</script>

<section class="page reading">
  <header class="page-head">
    <div>
      <h1>About RyoManager</h1>
      <p>See and manage everything this computer runs, stores and connects to.</p>
      <div class="specs"><span>Running <b>{updates.version || "…"}</b></span><span>GPL-3.0</span></div>
    </div>
    <Plate about />
  </header>

  <div class="rule">
    <h2>Updates</h2>
    <small class="ornament">01 / 03</small>
  </div>
  <div class="slab l-cut">
    <div class="row">
      <div>
        <b>Installed package</b><small>{status?.channel ? "Ryoku · " + status.channel : "Ryoku repository"}</small>
      </div>
      <code>{status?.version || (status && !status.installed ? "Not installed" : "—")}</code>
    </div>
    <div class="row">
      <div><b>Available version</b><small role="status" class:error={!!updates.error}>{message}</small></div>
      <div class="controls">
        <button class="l-plaque l-line" disabled={busy} onclick={() => check()}>Check for updates</button>
        {#if status?.update}
          <button class="l-plaque l-gold" disabled={busy} onclick={() => check(true)}>
            {busy && updates.pending.startsWith("Waiting") ? "Updating…" : "Update"}
          </button>
        {/if}
      </div>
    </div>
    <div class="row">
      <div><b>Ryoku system updates</b><small>Review desktop and system packages in Settings.</small></div>
      <SettingsLink page="updates" label="System updates" />
    </div>
    {#if status && !status.packaged && status.installed}
      <div class="row">
        <small>
          This is a local build. Update changes the installed Ryoku package only. The preview stays unchanged.
        </small>
      </div>
    {/if}
  </div>

  <div class="rule">
    <h2>History and privacy</h2>
    <small class="ornament">02 / 03</small>
  </div>
  <p>
    While the app runs, History saves resource readings, events and the busiest process names on this device for up to
    30 days. Pause or clear recording in History.
  </p>
  <div class="rule">
    <h2>Ryoku commands</h2>
    <small class="ornament">03 / 03</small>
  </div>
  <p>
    Use Super+K to find RyoManager commands. Ryoni can read summaries and make changes through Ryoku's desktop tools,
    and asks you before it changes anything. Only you can erase a volume or change its size. File paths, window titles
    and command lines stay out of the reports.
  </p>
  <div class="row"><code>ryoku-manager --help</code><code>ryoku agent search ryomanager</code></div>
</section>

<style>
  .error {
    color: var(--ryo-alert);
  }
  .row {
    flex-wrap: wrap;
  }
  code {
    overflow-wrap: anywhere;
  }
</style>
