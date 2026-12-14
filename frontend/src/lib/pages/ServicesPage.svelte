<script lang="ts">
  import Switch from "../components/Switch.svelte";
  import { onMount } from "svelte";
  import { Services, ManageService } from "../../../wailsjs/go/main/App";
  import type { main } from "../../../wailsjs/go/models";
  import Confirm from "../components/Confirm.svelte";
  import Segments from "../components/Segments.svelte";

  let scope = $state("user");
  let query = $state("");
  let failed = $state(false);
  let list = $state<main.Service[]>([]);
  let busy = $state(false);
  let error = $state("");
  let pending = $state<{ unit: string; action: string; opener: HTMLButtonElement }>();
  let needle = $derived(query.trim().toLowerCase());
  let rows = $derived(
    list.filter(
      (s) =>
        (!failed || s.active === "failed") &&
        [s.description, s.unit, s.active, s.sub].some((v) => v.toLowerCase().includes(needle)),
    ),
  );
  async function refresh(next: string) {
    if (busy) return;
    if (next !== scope) list = [];
    scope = next;
    busy = true;
    try {
      list = await Services(next);
      error = "";
    } catch (e) {
      error = String(e);
    } finally {
      busy = false;
    }
  }
  async function apply() {
    if (!pending) return;
    const { unit, action } = pending;
    pending = undefined;
    busy = true;
    try {
      await ManageService(unit, action.toLowerCase());
      list = await Services(scope);
      error = "";
    } catch (e) {
      error = String(e);
    } finally {
      busy = false;
    }
  }
  onMount(() => {
    void refresh("user");
  });
</script>

<section class="page list-page">
  <header class="page-head">
    <div>
      <h1>Services</h1>
      <p>Manage your loaded user services and inspect system services.</p>
    </div>
    <button class="l-plaque l-line" disabled={busy} onclick={() => refresh(scope)}>Refresh</button>
  </header>
  <div class="controls">
    <Segments
      label="Service scope"
      choices={[
        { id: "user", label: "User" },
        { id: "system", label: "System" },
      ]}
      value={scope}
      choose={refresh}
      disabled={busy}
    />
    <label class="l-search l-cut">
      <span class="l-glyph plain" aria-hidden="true">search</span>
      <input class="l-text-field" aria-label="Filter services" placeholder="Filter by unit or state" bind:value={query} />
    </label>
    <Switch label="Failed only" bind:checked={failed} /><small>{rows.length} services</small>
  </div>
  {#if error}<p role="alert" class="message">{error}</p>{/if}
  <div class="l-cut list-body">
    <div class="table-scroll l-scroll">
      <table>
        <thead>
          <tr>
            <th>Service</th><th>State</th>{#if scope === "user"}<th>Actions</th>{/if}
          </tr>
        </thead>
        <tbody>
          {#each rows as row (row.unit)}
            <tr>
              <td>{row.description}<small class="muted">{row.unit}</small></td>
              <td class:failed={row.active === "failed"}>{row.active} · {row.sub}</td>
              {#if scope === "user"}
                <td>
                  {#each row.active === "active" ? ["Restart", "Stop"] : ["Start"] as action}
                    <button
                      class="l-plaque l-quiet"
                      disabled={busy}
                      onclick={(event) => (pending = { unit: row.unit, action, opener: event.currentTarget })}
                    >
                      {action}
                    </button>
                  {/each}
                </td>
              {/if}
            </tr>
          {:else}<tr>
              <td colspan="3" class="empty">{busy ? "Reading services…" : "No matching services."}</td>
            </tr>{/each}
        </tbody>
      </table>
    </div>
  </div>
</section>
{#if pending}
  <Confirm
    opener={pending.opener}
    danger={pending.action !== "Start"}
    title={pending.action + " service?"}
    detail={pending.action + " " + pending.unit + " for this account. Apps depending on it may be interrupted."}
    action={pending.action}
    accept={apply}
    cancel={() => (pending = undefined)}
  />
{/if}

<style>
  td:not(:first-child) {
    white-space: nowrap;
    width: 1%;
  }
  .failed {
    color: var(--lithic-jasper);
  }
</style>
