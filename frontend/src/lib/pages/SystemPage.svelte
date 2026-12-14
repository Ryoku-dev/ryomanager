<script lang="ts">
  import { countUp } from "../motion";
  import type { Snapshot, History } from "../types";
  import type { Page } from "../navigation";
  import {
    formatDuration,
    formatBytes,
    formatPercent,
    formatRate,
    formatTemperature,
    formatGpuName,
    topGroups,
    combineSeries,
  } from "./performance/format";
  import DrivingList from "./performance/DrivingList.svelte";
  import Plate from "../components/Plate.svelte";
  import SparkGraph from "../components/SparkGraph.svelte";

  let {
    snapshot: s,
    history,
    openResource,
    openProcess,
    navigate,
  }: {
    snapshot: Snapshot | null;
    history: History;
    openResource: (id: string) => void;
    openProcess: (key: string) => void;
    navigate: (id: Page) => void;
  } = $props();

  let gpu = $derived(s?.gpus[0]);
  let net = $derived(s?.networks.find((n) => n.state === "up" && !["virtual", "loopback"].includes(n.kind)));
  let readings = $derived(
    s
      ? [
          {
            id: "cpu",
            name: "Processor",
            value: formatPercent(s.cpu.usage),
            series: history.cpu,
            detail: s.cpu.logicalCpus + " logical processors",
          },
          {
            id: "memory",
            name: "Memory",
            value: s.memory.total ? formatPercent((100 * s.memory.used) / s.memory.total) : "Unavailable",
            series: history.memory,
            detail: formatBytes(s.memory.used) + " / " + formatBytes(s.memory.total),
          },
          ...(gpu
            ? [
                {
                  id: "gpu:" + gpu.index,
                  name: "Graphics",
                  value: gpu.usage == null ? "Unavailable" : formatPercent(gpu.usage),
                  series: history.gpus[gpu.index]?.usage ?? [],
                  detail: gpu.temperature == null ? formatGpuName(gpu.name) : formatTemperature(gpu.temperature),
                },
              ]
            : []),
          ...(net
            ? [
                {
                  id: "network:" + net.name,
                  name: "Network",
                  value: formatRate(net.rxRate + net.txRate),
                  series: combineSeries([history.networks[net.name]?.rx ?? [], history.networks[net.name]?.tx ?? []]),
                  detail: net.name,
                },
              ]
            : []),
        ]
      : [],
  );
  let leaders = $derived(topGroups(s?.groups ?? [], (g) => g.cpu, formatPercent));
</script>

<section class="page reading">
  <div class="machine">
    <div>
      <h1>{s?.system.hostname ?? "Overview"}</h1>
      <p>{s?.system.os ?? "Collecting system information…"}</p>
      <div class="ruler ornament"></div>
      {#if s}
        <dl>
          <dt>Processor</dt>
          <dd>{s.system.cpuModel}</dd>
          <dt>Graphics</dt>
          <dd>{s.gpus.map((g) => g.name).join(", ") || "Unavailable"}</dd>
          <dt>Kernel</dt>
          <dd>{s.system.kernel}</dd>
          <dt>Up for</dt>
          <dd>{formatDuration(s.cpu.uptimeSeconds)}</dd>
        </dl>
      {/if}
    </div>
    <Plate />
  </div>
  <div class="rule">
    <h2>This computer</h2>
    <small class="ornament">01 / 02</small>
  </div>
  <div class="readings">
    {#each readings as r (r.id)}
      <button onclick={() => openResource(r.id)}>
        <span>{r.name}</span><strong use:countUp={r.value}></strong>
        <SparkGraph values={r.series.slice(-40)} max={r.name === "Network" ? "auto" : 100} label={r.name} />
        <small>{r.detail}</small>
      </button>
    {/each}
  </div>
  <div class="rule">
    <h2>Processes</h2>
    <small class="ornament">02 / 02</small>
  </div>
  <div class="links">
    <p>{s?.processCount ?? 0} processes · {s?.cpu.threads ?? 0} threads</p>
    <button class="l-plaque l-quiet" onclick={() => navigate("history")}>View history</button>
    <button class="l-plaque l-line" onclick={() => navigate("processes")}>All processes <span class="ornament" aria-hidden="true">→</span></button>
  </div>
  <DrivingList title="Highest CPU usage" metrics={leaders} onOpenProcess={openProcess} />
</section>

<style>
  .machine {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 21px;
    margin: 13px 0 21px;
  }
  .machine > div {
    min-width: 0;
    flex: 1;
  }
  @keyframes stamp {
    from {
      transform: scale(1.06);
    }
  }
  h1 {
    animation: stamp var(--lithic-motion-placard-in) var(--chisel);
    transform-origin: left;
    font: var(--ryo-name);
    overflow-wrap: anywhere;
    letter-spacing: calc(-0.04em * var(--ryo-track));
  }
  p {
    margin: 4px 0 8px;
  }
  dl {
    display: grid;
    grid-template-columns: auto 1fr;
    align-items: baseline;
    margin: 13px 0 0;
  }
  dt {
    font: 400 var(--ryo-10) var(--ryo-mono);
    color: var(--ryo-ink-ghost);
    padding-right: 13px;
  }
  dd {
    font: 400 13px/21px var(--ryo-ui);
    margin: 0;
    padding-left: 13px;
    border-left: 1px solid var(--ryo-line);
    overflow-wrap: anywhere;
  }
  .readings {
    display: grid;
    grid-template-columns: repeat(4, minmax(0, 1fr));
    gap: 21px;
  }
  .readings button {
    display: grid;
    min-width: 0;
    gap: 4px;
    text-align: left;
  }
  span,
  small {
    color: var(--ryo-ink-muted);
    font: 400 12px/16px var(--ryo-ui);
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  strong {
    font: var(--ryo-figure);
  }
  :global(:root:not([data-engraved])) {
    .machine {
      margin-block: 0;
    }
    dt,
    dd {
      font: var(--ryo-note);
      border: 0;
    }
    .readings {
      gap: 12px;
    }
    .readings button {
      padding: var(--lithic-size-card-inset);
      border: 1px solid var(--lithic-paint-card-stroke);
      border-radius: var(--lithic-corner-card);
      background: var(--lithic-paint-card) padding-box;
      box-shadow: var(--lithic-shadow-card);
    }
    .readings button:hover {
      background: color-mix(in srgb, var(--lithic-fg) calc(var(--lithic-alpha-hover-plane) * 100%), var(--lithic-paint-card));
    }
  }
  .links {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
    margin-bottom: 8px;
  }
  .links p {
    margin: 0 auto 0 0;
  }
  @media (max-width: 720px) {
    .readings {
      grid-template-columns: 1fr 1fr;
    }
  }
</style>
