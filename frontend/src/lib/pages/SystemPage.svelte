<script lang="ts">
  import type { Snapshot } from "../types";

  interface Props {
    snapshot?: Snapshot | null;
  }

  let {
    snapshot = null,
  }: Props = $props();

  const formatBytes = (bytes: number) => {
    const units = ["B", "KB", "MB", "GB", "TB"];
    let value = Math.max(0, bytes);
    let index = 0;
    while (value >= 1024 && index < units.length - 1) {
      value /= 1024;
      index++;
    }
    return `${value >= 10 || index < 2 ? value.toFixed(0) : value.toFixed(1)} ${units[index]}`;
  };

  let memoryLeaders = $derived([...(snapshot?.groups ?? [])].sort((a, b) => b.memory - a.memory).slice(0, 5));
</script>

<section class="page system-page">
  <header class="page-head"><h1>System</h1></header>
  <div class="system-hero l-cut">
    <div class="system-mark">力</div>
    <div class="system-copy"><h2>{snapshot?.system.hostname ?? "Collecting…"}</h2><p>{snapshot?.system.os ?? "Linux"}</p></div>
  </div>

  <div class="store-section-heading"><h2>Hardware and operating system</h2><i></i></div>
  <div class="system-register l-cut">
    <div><span>Processor</span><strong>{snapshot?.system.cpuModel ?? "—"}</strong></div>
    <div><span>CPU configuration</span><strong>{snapshot?.system.physicalCores ?? "—"} cores · {snapshot?.system.logicalCpus ?? "—"} threads</strong></div>
    <div><span>Memory</span><strong>{snapshot ? formatBytes(snapshot.memory.total) : "—"}</strong></div>
    <div><span>Graphics</span><strong>{snapshot?.gpus.map(gpu => gpu.name).join(", ") || "—"}</strong></div>
    <div><span>Operating system</span><strong>{snapshot?.system.os ?? "Linux"}</strong></div>
    <div><span>Kernel</span><strong>{snapshot?.system.kernel ?? "—"}</strong></div>
    <div><span>Running processes</span><strong>{snapshot?.processCount ?? "—"}</strong></div>
  </div>

  <div class="store-section-heading"><h2>Highest memory usage</h2><i></i></div>
  <div class="system-process-card l-cut">
    <div class="system-process-list">
      {#each memoryLeaders as group (group.key)}
        <div>
          <span><b>{group.name}</b><small>PID {group.leaderPid}</small></span>
          <strong>{formatBytes(group.memory)}</strong>
        </div>
      {/each}
    </div>
  </div>
</section>
