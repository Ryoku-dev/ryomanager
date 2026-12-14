<script lang="ts">
  import { HourlyPeaks } from "../../../wailsjs/go/main/App";
  import type { main } from "../../../wailsjs/go/models";
  let {
    metric,
    label,
    format,
    inspect,
  }: {
    metric: string;
    label: string;
    format: (value: number) => string;
    inspect: (time: number, until: number) => void;
  } = $props();
  const hour = 3600000;
  const columns = Array.from({ length: 24 }, (_, i) => i);
  const dayName = (time: number) => new Date(time).toLocaleDateString([], { month: "short", day: "numeric" });
  const key = (time: number) => dayName(time) + "-" + new Date(time).getHours();
  const description = (p: main.HourPeak) =>
    new Date(p.time).toLocaleString([], {
      month: "short",
      day: "numeric",
      hour: "2-digit",
      minute: "2-digit",
      second: "2-digit",
      timeZoneName: "short",
    }) +
    " · " +
    label +
    " " +
    format(p.value);

  let points = $state<main.HourPeak[]>([]);
  let error = $state("");
  let loading = $state(true);
  let maximum = $derived(Math.max(1, ...points.map((p) => p.value)));
  let dates = $derived.by(() => {
    const peakHours = new Map<string, main.HourPeak[]>();
    for (const p of points) {
      const id = key(p.time);
      if (!peakHours.has(id)) peakHours.set(id, []);
      peakHours.get(id)!.push(p);
    }
    const days = [];
    const cursor = new Date();
    cursor.setHours(12, 0, 0, 0);
    for (let i = 0; i <= 30; i++) {
      const date = dayName(cursor.getTime());
      days.push({ date, slots: columns.map((col) => peakHours.get(date + "-" + col) ?? []) });
      cursor.setDate(cursor.getDate() - 1);
    }
    return days;
  });

  $effect(() => {
    const resource = metric;
    let current = true;
    let timer = 0;
    loading = true;
    async function load() {
      try {
        const result = await HourlyPeaks(resource);
        if (current) {
          points = result;
          error = "";
        }
      } catch (e) {
        if (current) error = String(e);
      } finally {
        if (current) {
          loading = false;
          timer = window.setTimeout(load, 60000);
        }
      }
    }
    void load();
    return () => {
      current = false;
      window.clearTimeout(timer);
    };
  });

  function choose(time: number) {
    const t = new Date(time);
    const start = time - t.getMinutes() * 60000 - t.getSeconds() * 1000 - t.getMilliseconds();
    inspect(time, start + hour - 1);
  }
</script>

<div class="calendar slab l-cut">
  <div class="key">
    <b>Hourly peaks · {label}</b>
    <span>{points.length ? "Select a block to inspect its peak" : "Last 30 days"}</span>
    {#if points.length}<span>Low <i></i> {format(maximum)}</span>{/if}
  </div>
  {#if loading}
    <p>Reading history…</p>
  {:else if error}
    <p role="alert">{error}</p>
  {:else if !points.length}
    <p>No saved readings for {label.toLowerCase()}.</p>
  {:else}
    <div class="grid">
      <div class="hours">
        <span></span>
        {#each columns as col}<span>{String(col).padStart(2, "0")}</span>{/each}
      </div>
      {#each dates as day}
        <div class="hours">
          <span>{day.date}</span>
          {#each day.slots as slot}
            <div class="cell">
              {#each slot as peak}
                <button
                  style:--level={20 + 80 * Math.max(0, peak.value / maximum) + "%"}
                  data-peek={description(peak)}
                  aria-label={description(peak)}
                  onclick={() => choose(peak.time)}
                ></button>
              {/each}
            </div>
          {/each}
        </div>
      {/each}
    </div>
  {/if}
</div>

<style>
  .calendar {
    margin-top: 13px;
    padding-block: 13px;
  }
  .grid {
    max-height: clamp(130px, 29vh, 340px);
    overflow: auto;
    scrollbar-gutter: stable;
    scroll-padding-top: 22px;
  }
  .hours {
    display: grid;
    grid-template-columns: 64px repeat(24, minmax(16px, 1fr));
    gap: 3px;
    margin-bottom: 3px;
  }
  .hours:first-child {
    position: sticky;
    top: 0;
    background: var(--ryo-panel);
    z-index: 1;
  }
  .hours span {
    text-align: center;
    font: 400 var(--ryo-10)/18px var(--ryo-mono);
    color: var(--ryo-ink-muted);
  }
  .hours span:first-child {
    text-align: left;
  }
  .cell {
    display: flex;
    gap: 1px;
    background: var(--ryo-tint5);
  }
  .cell button {
    flex: 1;
    background: color-mix(in srgb, var(--ryo-signal) var(--level), transparent);
  }
  .cell button:hover {
    outline: 2px solid var(--ryo-ink);
    outline-offset: -2px;
  }
  .key {
    display: flex;
    align-items: center;
    flex-wrap: wrap;
    gap: 4px 13px;
    margin-bottom: 8px;
  }
  .key span {
    font-size: 12px;
    color: var(--ryo-ink-muted);
  }
  .key span:last-child {
    margin-left: auto;
  }
  .key i {
    display: inline-block;
    width: 68px;
    height: 9px;
    background: linear-gradient(90deg, var(--ryo-tint10), var(--ryo-signal));
  }
</style>
