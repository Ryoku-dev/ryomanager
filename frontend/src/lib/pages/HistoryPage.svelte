<script lang="ts">
  import { History, InspectFrame, RecordHistory, ClearHistory, ExportHistory } from "../../../wailsjs/go/main/App";
  import type { main } from "../../../wailsjs/go/models";
  import { formatRate, formatPercent, formatTemperature, formatBytes } from "./performance/format";
  import OnTime from "../components/OnTime.svelte";
  import Confirm from "../components/Confirm.svelte";
  import ActivityCalendar from "../components/ActivityCalendar.svelte";
  import TimelineChart from "../components/TimelineChart.svelte";
  import Picker from "../components/Picker.svelte";

  const periods = { "15m": 15, "1h": 60, "6h": 360, "24h": 1440, "3d": 4320, "7d": 10080, "30d": 43200 };
  const metrics = {
    cpu: "CPU",
    memory: "Memory",
    disk: "Disk",
    network: "Network",
    gpu: "GPU",
    temperature: "Temperature",
    battery: "Battery",
    processes: "Processes",
  };
  type Metric = keyof typeof metrics;
  type Sort = "cpu" | "memory" | "disk";
  let period = $state<keyof typeof periods>("1h");
  let metric = $state<Metric>("cpu");
  let duration = $derived(periods[period] * 60000);
  let end = $state(0);
  let data = $state<main.Timeline>();
  let frame = $state<main.Frame>();
  let selected = $state(0);
  let sort = $state<Sort>("cpu");
  let filter = $state("");
  let powered = $state(false);
  let calendar = $state(false);
  let confirm = $state(false);
  let clearButton = $state<HTMLButtonElement>();
  const resources = (Object.keys(metrics) as Metric[]).map((id) => ({ id, label: metrics[id] }));
  const ranges = (Object.keys(periods) as (keyof typeof periods)[]).map((id) => ({
    id,
    label:
      id.slice(0, -1) +
      " " +
      (id.endsWith("m") ? "minutes" : id.endsWith("d") ? "days" : id === "1h" ? "hour" : "hours"),
  }));
  let saved = $state("");
  async function exportCSV() {
    busy = true;
    try {
      saved = await ExportHistory(period, end);
    } catch (e) {
      saved = String(e);
    } finally {
      busy = false;
    }
  }
  let busy = $state(false);
  let error = $state("");
  let revision = $state(0);
  let points = $derived(data?.points ?? []);
  let time = $derived(selected || points.at(-1)?.time || 0);
  let tasks = $derived([...(frame?.tasks ?? [])].sort((a, b) => (b[sort] ?? -1) - (a[sort] ?? -1)));
  let events = $derived(data?.events.filter((e) => e.label.toLowerCase().includes(filter.trim().toLowerCase())) ?? []);
  const stamp = (t: number) =>
    new Date(t).toLocaleString([], {
      month: "short",
      day: "numeric",
      hour: "2-digit",
      minute: "2-digit",
      second: "2-digit",
    });

  function format(key: Metric, value: number | undefined) {
    if (value == null) return "Unavailable";
    if (key === "processes") return String(value);
    if (key === "temperature") return formatTemperature(value);
    if (key === "disk" || key === "network") return formatRate(value);
    return formatPercent(value);
  }
  function range(next: keyof typeof periods, until = 0) {
    selected = 0;
    saved = "";
    end = until;
    period = next;
    data = undefined;
    revision++;
  }

  $effect(() => {
    const requested = { period, metric, end, revision };
    let current = true;
    let timer = 0;
    async function load() {
      try {
        const report = await History(requested.period, requested.metric, requested.end);
        if (current) {
          data = report;
          if (
            selected &&
            (!report.points.length ||
              selected < report.points[0].time ||
              selected > report.points[report.points.length - 1].time)
          )
            selected = 0;
          error = "";
        }
      } catch (e) {
        if (current) error = String(e);
      }
      if (current && !requested.end)
        timer = window.setTimeout(load, data?.recording && !data.points.length ? 1500 : 10000);
    }
    void load();
    return () => {
      current = false;
      window.clearTimeout(timer);
    };
  });

  $effect(() => {
    const at = time;
    let current = true;
    frame = undefined;
    if (at) {
      void InspectFrame(at)
        .then((result) => {
          if (current) frame = result;
        })
        .catch((e) => {
          if (current) error = String(e);
        });
    }
    return () => {
      current = false;
    };
  });

  async function change(clear: boolean) {
    confirm = false;
    busy = true;
    try {
      if (clear) {
        await ClearHistory();
        calendar = false;
        range(period);
      } else {
        await RecordHistory(!data?.recording);
        revision++;
      }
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
      <h1>History</h1>
      <p>Choose a point or event to see the busiest processes at that time.</p>
    </div>
    <div class="controls">
      <button class="l-plaque l-quiet" disabled={busy || !data} onclick={() => change(false)}>
        {data?.recording ? "Pause recording" : "Resume recording"}
      </button>
      <button
        class="l-plaque l-line"
        data-peek="Save all resource readings in this period"
        disabled={busy || !points.length}
        onclick={exportCSV}
      >
        Export CSV
      </button>
      <button class="l-plaque l-line" disabled={busy || !data} bind:this={clearButton} onclick={() => (confirm = true)}>
        Clear history
      </button>
    </div>
  </header>
  {#if saved}<div class="saved" role="status">
      {saved} <button class="l-icon-plaque l-quiet l-small" aria-label="Dismiss export message" onclick={() => (saved = "")}><span class="l-glyph" aria-hidden="true">close</span></button>
    </div>{/if}
  {#if error}<div role="alert" class="message">{error} <button class="l-plaque l-quiet l-small" onclick={() => revision++}>Retry</button></div>{/if}
  <div class="controls">
    <Picker
      label="Resource"
      choices={resources}
      value={metric}
      choose={(id) => {
        metric = id;
        selected = 0;
      }}
    />
    <Picker label="History range" choices={ranges} value={period} choose={(id) => range(id)} />
    <button
      class="l-plaque l-quiet"
      aria-label="Previous period"
      disabled={(end || Date.now()) - duration <= Date.now() - periods["30d"] * 60000}
      onclick={() => range(period, (end || Date.now()) - duration)}
    >
      <span class="ornament">←</span><span class="l-glyph plain" aria-hidden="true">chevron_left</span>
    </button>
    <button
      class="l-plaque l-quiet"
      aria-label="Next period"
      disabled={!end}
      onclick={() => range(period, end + duration >= Date.now() - 15000 ? 0 : end + duration)}
    >
      <span class="ornament">→</span><span class="l-glyph plain" aria-hidden="true">chevron_right</span>
    </button>
    <button class="l-plaque l-line" onclick={() => range(period)}>Latest</button>
    <button
      class="l-plaque l-line"
      data-back={calendar || undefined}
      aria-expanded={calendar}
      onclick={() => {
        powered = false;
        calendar = !calendar;
      }}
    >
      Hourly map <span class="ornament" aria-hidden="true">{calendar ? "−" : "+"}</span>
    </button>
    <button
      class="l-plaque l-line"
      data-back={powered || undefined}
      aria-expanded={powered}
      onclick={() => {
        calendar = false;
        powered = !powered;
      }}
    >
      Power-on time <span class="ornament" aria-hidden="true">{powered ? "−" : "+"}</span>
    </button>
  </div>
  <div class="specs">
    <span>{data ? (data.recording ? "Recording" : "Paused") : "Reading history…"}</span>
    <span>Every 15 s while open</span><span>30 days on this device</span>
    {#if end}<span>Until {stamp(end)}</span>{/if}
  </div>
  {#if powered}<OnTime
      inspect={(until) => {
        range("24h", until);
        powered = false;
      }}
    />{/if}
  {#if calendar}
    <ActivityCalendar
      {metric}
      label={metrics[metric]}
      format={(v) => format(metric, v)}
      inspect={(peak, until) => {
        range("1h", until);
        selected = peak;
        calendar = false;
      }}
    />
  {/if}
  {#if points.length}
    <div class="slab l-cut chart">
      <div class="chart-title">
        <strong>{metrics[metric]} · {frame ? format(metric, frame.reading[metric]) : "…"}</strong><time>
          {stamp(time)}
        </time>
      </div>
      <TimelineChart {points} {metric} selected={time} {duration} select={(t) => (selected = t)} />
    </div>
    <div class="specs">
      {#if frame}
        {#each Object.entries(metrics) as [key, label]}
          {@const value = frame.reading[key as Metric]}
          {#if value != null}<span>{label} <b>{format(key as Metric, value)}</b></span>{/if}
        {/each}
      {/if}
    </div>
    <div class="split">
      <section>
        <div class="rule">
          <h2>Busiest processes</h2>
          <small class="ornament">01 / 02</small>
        </div>
        <div class="l-cut slab">
          <table>
            <thead>
              <tr>
                <th>Name</th><th>PID</th>
                {#each ["cpu", "memory", "disk"] as key}
                  <th>
                    <button onclick={() => (sort = key as Sort)}>
                      {metrics[key as Sort]}{sort === key ? " ↓" : ""}
                    </button>
                  </th>
                {/each}
              </tr>
            </thead>
            <tbody>
              {#each tasks as task}
                <tr>
                  <td>{task.name}</td><td>{task.pid}</td><td>{formatPercent(task.cpu)}</td><td>
                    {formatBytes(task.memory)}
                  </td><td>{task.disk == null ? "—" : formatRate(task.disk)}</td>
                </tr>
              {/each}
            </tbody>
          </table>
        </div>
      </section>
      <section>
        <div class="rule">
          <h2>Events</h2>
          <small class="ornament">02 / 02</small>
        </div>
        <label class="l-search l-cut">
          <span class="l-glyph plain" aria-hidden="true">search</span>
          <input class="l-text-field" bind:value={filter} aria-label="Search events" placeholder="Search recent events" />
        </label>
        <div class="events">
          {#each events as event}
            <button
              class:warning={event.kind === "warning"}
              aria-pressed={event.time === time}
              onclick={() => (selected = event.time)}
            >
              <span>{event.label}</span><small>{stamp(event.time)}</small>
            </button>
          {:else}<p class="empty">No matching events.</p>{/each}
        </div>
      </section>
    </div>
  {:else if data}
    <p class="empty">
      {data.recording && !end
        ? "No samples yet. The first reading appears after the collector warms up."
        : "No readings in this period."}
    </p>
  {/if}
</section>

{#if confirm}
  <Confirm
    opener={clearButton}
    title="Clear all history?"
    detail="This permanently removes saved readings, process names and events for all dates. Your recording preference stays the same."
    action="Clear history"
    accept={() => change(true)}
    cancel={() => (confirm = false)}
  />
{/if}

<style>
  button[aria-expanded="true"] {
    --l-stroke: var(--ryo-signal);
  }
  :global(:root:not([data-engraved])) button[aria-expanded="true"] {
    --l-fill: var(--lithic-paint-chip-on);
    --l-ink: var(--lithic-paint-chip-on-ink);
    --l-stroke: transparent;
  }
  .saved {
    margin-bottom: 8px;
    overflow-wrap: anywhere;
    color: var(--ryo-ink-muted);
  }
  .chart {
    margin-top: 13px;
    padding-top: 13px;
  }
  .chart-title {
    display: flex;
    justify-content: space-between;
    align-items: center;
  }
  strong {
    font: var(--ryo-figure);
  }
  time {
    font: 400 var(--ryo-11) var(--ryo-mono);
    color: var(--ryo-ink-muted);
  }
  .split {
    display: grid;
    grid-template-columns: minmax(0, 1.7fr) minmax(235px, 1fr);
    gap: 21px;
  }
  table {
    width: 100%;
    border-collapse: collapse;
    text-align: right;
    font-size: 13px;
  }
  td,
  th {
    padding: 8px 4px;
    white-space: nowrap;
  }
  th {
    font-weight: 500;
    color: var(--ryo-ink-muted);
  }
  td {
    border-top: 1px solid var(--ryo-line);
  }
  :is(td, th):first-child {
    text-align: left;
    max-width: 130px;
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .events {
    max-height: 550px;
    overflow: auto;
    margin-top: 8px;
  }
  .events button {
    width: 100%;
    display: grid;
    text-align: left;
    padding: 8px;
    border-bottom: 1px solid var(--ryo-line);
    overflow-wrap: anywhere;
  }
  .events button[aria-pressed="true"] {
    background: var(--ryo-tint10);
  }
  :global(:root:not([data-engraved])) .events button {
    border: 0;
    border-radius: var(--lithic-corner-row-hover);
  }
  .warning span {
    color: var(--lithic-amber);
  }
  .events small {
    font: 400 var(--ryo-10)/18px var(--ryo-mono);
    color: var(--ryo-ink-muted);
  }
  @media (max-width: 1080px) {
    .split {
      display: flex;
      flex-direction: column-reverse;
      gap: 0;
    }
    .events {
      max-height: 160px;
    }
  }
</style>
