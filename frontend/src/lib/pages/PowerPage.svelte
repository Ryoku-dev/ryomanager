<script lang="ts">
  import { onMount, tick } from "svelte";
  import { Power, SetChargeLimit, SetPowerProfile } from "../../../wailsjs/go/main/App";
  import type { main } from "../../../wailsjs/go/models";
  import type { Snapshot } from "../types";
  import Picker from "../components/Picker.svelte";
  import SettingsLink from "../components/SettingsLink.svelte";
  import UsageBar from "../components/UsageBar.svelte";
  import { formatPercent, formatWatts, formatDuration } from "./performance/format";

  let { snapshot, openResource }: { snapshot: Snapshot | null; openResource: (id: string) => void } = $props();
  const names: Record<string, string> = {
    "power-saver": "Power saver",
    balanced: "Balanced",
    performance: "Performance",
  };
  let report = $state<main.PowerReport>();
  let busy = $state(false);
  let changing = $state(false);
  let error = $state("");
  let previous = $state("");
  let placard: HTMLDivElement;
  let undoButton: HTMLButtonElement;
  let disposed = false;
  const battery = $derived(snapshot?.energy);
  const health = $derived(
    battery?.batteryEnergyDesign && battery.batteryEnergyFull != null
      ? (100 * battery.batteryEnergyFull) / battery.batteryEnergyDesign
      : null,
  );
  const options = $derived(
    (report?.profiles ?? []).filter((id) => Object.hasOwn(names, id)).map((id) => ({ id, label: names[id] })),
  );

  async function refresh() {
    if (busy || changing || document.hidden) return;
    busy = true;
    try {
      const updated = await Power();
      if (disposed || changing) return;
      if (report && report.active_profile !== updated.active_profile && placard.hasAttribute("data-l-open")) {
        previous = "";
        undoButton.click();
      }
      report = updated;
      error = "";
    } catch (e) {
      error = String(e);
    } finally {
      busy = false;
    }
  }
  async function setProfile(profile: string, undo = false) {
    if (!report || !profile || changing || profile === report.active_profile) return;
    const current = report.active_profile;
    changing = true;
    error = "";
    try {
      const next = await SetPowerProfile(current, profile);
      if (disposed) return;
      report = next;
      if (!undo) {
        previous = current;
        await tick();
        placard.dispatchEvent(new CustomEvent("lithic:placard-show", { bubbles: true, detail: { target: placard } }));
      }
    } catch (e) {
      error = String(e);
    } finally {
      changing = false;
    }
  }
  async function limitCharge(id: string) {
    if (changing || Number(id) === report?.charge_limit) return;
    changing = true;
    error = "";
    try {
      report = await SetChargeLimit(Number(id));
    } catch (e) {
      error = String(e);
    } finally {
      changing = false;
    }
  }
  const limits = $derived(
    [...new Set([60, 70, 80, 90, 100, report?.charge_limit ?? 100])]
      .sort((a, b) => a - b)
      .map((n) => ({ id: String(n), label: n === 100 ? "Charge fully" : n + "%" })),
  );
  function undoKey(e: KeyboardEvent) {
    if (
      e.ctrlKey &&
      e.key === "z" &&
      !e.defaultPrevented &&
      !(e.target instanceof HTMLInputElement) &&
      placard.hasAttribute("data-l-open")
    ) {
      e.preventDefault();
      undoButton.click();
    }
  }
  onMount(() => {
    void refresh();
    window.addEventListener("focus", refresh);
    const timer = window.setInterval(refresh, 15000);
    return () => {
      disposed = true;
      window.clearInterval(timer);
      window.removeEventListener("focus", refresh);
    };
  });
</script>

<svelte:window onkeydown={undoKey} />
<section class="page reading">
  <header class="page-head">
    <div>
      <h1>Power</h1>
      <p>Balance performance and battery life with Ryoku’s system profile.</p>
    </div>
    <button class="l-plaque l-line" disabled={busy || changing} onclick={refresh}>Refresh</button>
  </header>
  {#if error}<p class="message" role="alert">{error}</p>{/if}
  <div class="rule">
    <h2>Power mode</h2>
    <small class="ornament">01 / 02</small>
  </div>
  <div class="l-cut slab">
    <div class="row">
      <div>
        <b>System profile</b><small role="status">
          {changing
            ? "Applying profile…"
            : report?.active_profile === "performance"
              ? "Favors speed and may use more power."
              : report?.active_profile === "power-saver"
                ? "Reduces power use and peak speed."
                : report?.active_profile === "balanced"
                  ? "Adjusts performance to demand."
                  : busy
                    ? "Reading profile…"
                    : "The profile service is unavailable."}
        </small>
      </div>
      {#if options.length && report}
        <Picker
          label="Power profile"
          choices={options}
          value={report.active_profile}
          choose={setProfile}
          disabled={changing}
        />
      {/if}
    </div>
    <div class="row">
      <div>
        <b>Processor</b><small>
          {snapshot?.cpu.governor ? "Active governor · " + snapshot.cpu.governor : "Governor unavailable"}
        </small>
      </div>
      <button class="l-plaque l-line" onclick={() => openResource("cpu")}>CPU activity <span class="ornament" aria-hidden="true">→</span></button>
    </div>
    {#if report?.aspm_supported}
      <div class="row">
        <div><b>PCIe power saving</b><small>Power policy for idle devices</small></div>
        <code>{report.aspm}</code>
      </div>
    {/if}
    <div class="row">
      <div>
        <b>Graphics</b><small>
          {report?.graphics
            ? "Current mode · " + report.graphics
            : snapshot?.gpus.map((g) => g.name).join(", ") || "GPU settings"}
        </small>
      </div>
      <SettingsLink label="Graphics settings" page="graphics" />
    </div>
  </div>
  <div class="rule">
    <h2>Power source</h2>
    <small>
      <span class="ornament">02 / 02 ·</span> {battery?.source === "battery" ? "Battery" : battery?.source === "ac" ? "AC power" : "Unknown"}
    </small>
  </div>
  <div class="l-cut slab">
    {#if battery?.batteryPercent != null}
      <div class="row">
        <div class="charge">
          <b>{formatPercent(battery.batteryPercent)} · {battery.batteryStatus || "Battery"}</b>
          <UsageBar label="Battery charge" value={battery.batteryPercent} total={100} />
          <small>
            {[
              battery.batteryPower == null ? "" : formatWatts(battery.batteryPower) + " draw",
              battery.timeToEmptySeconds == null ? "" : formatDuration(battery.timeToEmptySeconds) + " left",
            ]
              .filter(Boolean)
              .join(" · ")}
          </small>
        </div>
        <button class="l-plaque l-line" onclick={() => openResource("energy")}>Energy use <span class="ornament" aria-hidden="true">→</span></button>
      </div>
      {#if health != null || battery.cycleCount != null}
        <div class="row">
          <div>
            <b>Battery health</b><small>
              {health == null ? "Design capacity unavailable" : formatPercent(health) + " of design capacity"}
            </small>
          </div>
          {#if battery.cycleCount != null}<code>{battery.cycleCount} cycles</code>{/if}
        </div>
      {/if}
      {#if report?.charge_limit_supported}
        <div class="row">
          <div><b>Charge limit</b><small>Stopping at 80% keeps a battery healthy longer when mostly plugged in.</small></div>
          <Picker
            label="Charge limit"
            choices={limits}
            value={String(report.charge_limit)}
            choose={limitCharge}
            disabled={changing}
          />
        </div>
      {/if}
    {:else}
      <div class="row">
        <b>No battery reading</b><button class="l-plaque l-line" onclick={() => openResource("energy")}>
          Energy use <span class="ornament" aria-hidden="true">→</span>
        </button>
      </div>
    {/if}
    <div class="row">
      <div><b>Power and sleep</b><small>Choose when the screen dims, locks and sleeps.</small></div>
      <SettingsLink label="Power settings" page="power" />
    </div>
  </div>
</section>
<div class="l-placard-stack">
  <div bind:this={placard} class="l-placard l-cut" role="status" hidden data-l-autoclose>
    <span class="l-placard-message">Profile changed to {names[report?.active_profile ?? ""] ?? "system default"}</span>
    <button
      bind:this={undoButton}
      class="l-placard-action l-cut"
      data-l-placard-close
      onclick={() => setProfile(previous, true)}
    >
      Undo
    </button>
    <i class="l-placard-blade" aria-hidden="true"></i>
  </div>
</div>

<style>
  .charge {
    flex: 1 1 240px;
    max-width: 60%;
  }
  .charge :global(.l-blade) {
    margin-block: 8px;
  }
  .row {
    flex-wrap: wrap;
  }
  .row > div:first-child {
    flex: 1 1 240px;
  }
  .l-placard[hidden] {
    display: none;
  }
</style>
