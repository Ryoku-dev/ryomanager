<script lang="ts">
  import type { main } from "../../../wailsjs/go/models";
  let {
    points,
    metric,
    selected,
    select,
    duration,
  }: {
    points: main.Reading[];
    metric: Exclude<keyof main.Reading, "time" | "convertValues">;
    selected: number;
    select: (time: number) => void;
    duration: number;
  } = $props();

  let first = $derived(points[0]?.time ?? 0);
  let last = $derived(points.at(-1)?.time ?? 0);
  let ceiling = $derived(
    ["memory", "cpu", "gpu", "battery"].includes(metric) ? 100 : Math.max(1, ...points.map((p) => p[metric] ?? 0)),
  );
  const x = (t: number) => (first === last ? 50 : (100 * (t - first)) / (last - first));
  const y = (v: number) => 100 * (1 - Math.min(1, v / ceiling));
  let path = $derived.by(() => {
    let d = "",
      previous = 0;
    for (const p of points) {
      const v = p[metric];
      if (v == null) {
        previous = 0;
        continue;
      }
      const gap = !previous || p.time - previous > Math.max(40000, (duration / 500) * 2.5);
      d += (gap ? "M" : "L") + x(p.time) + "," + y(v) + (gap ? "h.22" : "");
      previous = p.time;
    }
    return d;
  });
  let cursor = $derived(
    points.reduce((best, p, i) => (Math.abs(p.time - selected) < Math.abs(points[best].time - selected) ? i : best), 0),
  );
  function seek(clientX: number, element: HTMLElement) {
    const rect = element.getBoundingClientRect();
    const t = first + ((last - first) * (clientX - rect.left)) / rect.width;
    const point = points.reduce((a, p) => (Math.abs(p.time - t) < Math.abs(a.time - t) ? p : a));
    select(point.time);
  }
  const stamp = (time: number) =>
    new Date(time).toLocaleString([], {
      month: "short",
      day: "numeric",
      hour: "2-digit",
      minute: "2-digit",
      second: "2-digit",
    });
</script>

{#if path}
  <div
    class="timeline"
    role="slider"
    tabindex="0"
    aria-label="Inspect recorded time"
    aria-valuemin="0"
    aria-valuemax={points.length - 1}
    aria-valuenow={cursor}
    aria-valuetext={stamp(selected)}
    onpointerdown={(e) => {
      e.currentTarget.setPointerCapture(e.pointerId);
      seek(e.clientX, e.currentTarget);
    }}
    onpointermove={(e) => {
      if (e.currentTarget.hasPointerCapture(e.pointerId)) seek(e.clientX, e.currentTarget);
    }}
    onkeydown={(e) => {
      const positions: Record<string, number> = {
        Home: 0,
        End: points.length - 1,
        ArrowLeft: cursor - 1,
        ArrowDown: cursor - 1,
        ArrowUp: cursor + 1,
        ArrowRight: cursor + 1,
      };
      if (Object.hasOwn(positions, e.key)) {
        e.preventDefault();
        select(points[Math.max(0, Math.min(points.length - 1, positions[e.key]))].time);
      }
    }}
  >
    <svg viewBox="0 0 100 100" preserveAspectRatio="none" aria-hidden="true">
      <path
        d={path}
        fill="none"
        stroke="currentColor"
        stroke-width="1.75"
        stroke-linecap="round"
        stroke-linejoin="round"
        vector-effect="non-scaling-stroke"
      />
    </svg>
    <i style:left={Math.max(0, Math.min(100, x(selected))) + "%"}></i>
  </div>
  <div class="axis">
    <span>{stamp(first)}</span>{#if first !== last}<span>{stamp(last)}</span>{/if}
  </div>
{:else}
  <p class="empty">No readings for this metric during this period.</p>
{/if}

<style>
  .timeline {
    height: clamp(105px, 17vh, 220px);
    position: relative;
    touch-action: none;
    margin-top: 13px;
    cursor: crosshair;
    color: var(--ryo-trace);
    background: var(--ryo-hatch);
    border-bottom: 1px solid var(--ryo-line);
  }
  svg {
    width: 100%;
    height: 100%;
    overflow: visible;
  }
  i {
    position: absolute;
    width: 2px;
    top: 0;
    bottom: 0;
    background: var(--ryo-signal);
    pointer-events: none;
  }
  .axis {
    display: flex;
    justify-content: space-between;
    margin: 8px 0;
    color: var(--ryo-ink-muted);
    font: 400 var(--ryo-10) var(--ryo-mono);
  }
</style>
