<script lang="ts">
  import ProcessIcon from "../../components/ProcessIcon.svelte";
  import type { DrivingMetric } from "./format";

  let {
    title = "Top process groups",
    metrics = [],
    emptyReason = "No process-level attribution is available.",
    onOpenProcess,
  }: {
    title?: string;
    metrics?: DrivingMetric[];
    emptyReason?: string;
    onOpenProcess: (key: string) => void;
  } = $props();

  let peak = $derived(Math.max(1, ...metrics.map((entry) => entry.value)));
</script>

<section class="l-cut perf-drivers" aria-label={title}>
  <header>
    <div>
      <span>{title}</span>
    </div>
    <b>{metrics.length}</b>
  </header>
  {#if metrics.length > 0}
    <div class="perf-driver-list">
      {#each metrics as entry, index (entry.group.key)}
        <button type="button" class="perf-driver-row" onclick={() => onOpenProcess(entry.group.key)}>
          <span class="driver-rank ornament">{String(index + 1).padStart(2, "0")}</span>
          <ProcessIcon iconKey={entry.group.iconKey} name={entry.group.name} kind={entry.group.key === "kernel" ? "kernel" : entry.group.unit ? "unit" : "app"} />
          <span class="perf-driver-name">
            <b>{entry.group.name}</b>
            <small>{entry.group.subtitle}</small>
          </span>
          <i aria-hidden="true" style={`--leader:${Math.max(0, Math.min(100, (entry.value / peak) * 100))}%`}></i>
          <strong>{entry.label}</strong>
        </button>
      {/each}
    </div>
  {:else}
    <p class="perf-driver-empty">{emptyReason}</p>
  {/if}
</section>
