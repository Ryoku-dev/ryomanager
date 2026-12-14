<script lang="ts">
  import { onMount } from "svelte";
  import { Activity } from "../../../wailsjs/go/main/App";
  import type { main } from "../../../wailsjs/go/models";
  let { inspect }: { inspect: (end: number) => void } = $props();
  let report = $state<main.ActivityReport>();
  let error = $state("");
  const dayLabel = (date: string) =>
    new Date(date + "T12:00:00").toLocaleDateString(undefined, { month: "short", day: "numeric" });
  function selectDay(day: string) {
    const next = new Date(day + "T00:00:00");
    next.setDate(next.getDate() + 1);
    inspect(next.getTime() > Date.now() ? 0 : next.getTime() - 1);
  }
  onMount(() => {
    void Activity()
      .then((v) => (report = v))
      .catch((e) => (error = String(e)));
  });
</script>

<div class="slab l-cut usage">
  {#if error}<p class="message" role="alert">{error}</p>
  {:else if !report}<p role="status">Reading the system journal…</p>
  {:else if !report.days.length}<p>No daily activity is available in the system journal.</p>
  {:else}
    <div class="row"><b>Time powered on</b><small>Last 14 days · hours awake, excluding sleep</small></div>
    <div class="days">
      {#each report.days as day}
        <button
          aria-label={dayLabel(day.date) + ", " + day.hours + " hours. Inspect resource history"}
          onclick={() => selectDay(day.date)}
        >
          <span>{day.hours.toFixed(1)}</span><i style:--time={Math.min(day.hours, 24) / 24}></i><span>
            {dayLabel(day.date)}
          </span>
        </button>
      {/each}
    </div>
    <p>
      Journal since {report.since} · {report.boots} boots. Choose a day to see recorded resources for the 24 hours ending
      then.
    </p>
  {/if}
</div>

<style>
  .usage {
    margin-block: 13px;
    padding-block: 13px;
  }
  .days {
    display: grid;
    grid-template-columns: repeat(14, minmax(0, 1fr));
    gap: 4px;
    animation: print-map 900ms var(--out-cubic);
  }
  button {
    font: 400 var(--ryo-10)/16px var(--ryo-mono);
    padding: 4px 0;
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 4px;
  }
  i {
    height: 64px;
    width: 13px;
    display: flex;
    align-items: end;
    background: var(--lithic-field);
  }
  i::after {
    content: "";
    width: 100%;
    height: calc(var(--time) * 100%);
    background: var(--lithic-sel);
    clip-path: polygon(0 var(--lithic-cut-token), var(--lithic-cut-token) 0, 100% 0, 100% 100%, 0 100%);
  }
  p {
    font-size: 13px;
    margin-top: 8px;
  }
  @media (max-width: 1130px) {
    .days {
      grid-template-columns: repeat(7, minmax(0, 1fr));
    }
  }
</style>
