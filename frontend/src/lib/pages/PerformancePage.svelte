<script lang="ts">
  import type { History, NetworkInfo, Snapshot } from "../types";
  import "../styles/performance.css";
  import CpuPanel from "./performance/CpuPanel.svelte";
  import DiskPanel from "./performance/DiskPanel.svelte";
  import EnergyPanel from "./performance/EnergyPanel.svelte";
  import GpuPanel from "./performance/GpuPanel.svelte";
  import MemoryPanel from "./performance/MemoryPanel.svelte";
  import NetworkPanel from "./performance/NetworkPanel.svelte";
  import Rail from "./performance/Rail.svelte";
  import ThermalPanel from "./performance/ThermalPanel.svelte";
  import { formatBytes, type RailItem } from "./performance/format";

  let {
    snapshot,
    history,
    onOpenProcess,
    selected = $bindable("cpu"),
  }: {
    snapshot: Snapshot | null;
    history: History;
    selected?: string;
    onOpenProcess: (key: string) => void;
  } = $props();

  const interfaceIsUp = (network: NetworkInfo) => {
    const state = network.state.toLowerCase();
    if (/(^|\s)(up|connected|activated|routable)(\s|$)/.test(state)) return true;
    return (
      (network.kind === "virtual" || network.kind === "loopback") && !/(down|notpresent|lowerlayerdown)/.test(state)
    );
  };

  let onlineNetworks = $derived(snapshot?.networks.filter(interfaceIsUp) ?? []);
  let directNetworks = $derived(
    onlineNetworks.filter((network) => network.kind !== "virtual" && network.kind !== "loopback"),
  );
  let foldedNetworks = $derived(
    onlineNetworks.filter((network) => network.kind === "virtual" || network.kind === "loopback"),
  );
  let railItems = $derived.by((): RailItem[] => [
    { id: "cpu", label: "CPU", meta: snapshot ? snapshot.cpu.logicalCpus + " logical processors" : "Processor" },
    {
      id: "memory",
      label: "Memory",
      meta: snapshot ? formatBytes(snapshot.memory.total) + " physical memory" : "Physical memory",
    },
    ...(snapshot?.disks.map((disk) => ({
      id: "disk:" + disk.name,
      label: disk.name,
      meta: disk.model ?? disk.kind + " · " + formatBytes(disk.capacity),
    })) ?? []),
    ...directNetworks.map((network) => ({
      id: "network:" + network.name,
      label: network.name,
      meta: network.kind === "wifi" ? (network.ssid ?? "Wi-Fi") : network.kind === "ethernet" ? "Ethernet" : "Network",
    })),
    ...(foldedNetworks.length
      ? [{ id: "network:other", label: "Other", meta: foldedNetworks.length + " virtual / loopback" }]
      : []),
    ...(snapshot?.gpus.map((gpu) => ({ id: "gpu:" + gpu.index, label: "GPU " + (gpu.index + 1), meta: gpu.name })) ??
      []),
    {
      id: "energy",
      label: "Energy",
      meta: snapshot?.energy.source === "ac" ? "AC power" : snapshot?.energy.source === "battery" ? "Battery" : "Power",
    },
    { id: "thermals", label: "Thermals", meta: (snapshot?.thermal.sensors.length ?? 0) + " sensors" },
  ]);

  $effect(() => {
    if (!railItems.some((item) => item.id === selected)) {
      selected = railItems[0]?.id ?? "cpu";
    }
  });

  let selectedDisk = $derived(
    selected.startsWith("disk:") ? (snapshot?.disks.find((disk) => `disk:${disk.name}` === selected) ?? null) : null,
  );
  let selectedGpu = $derived(
    selected.startsWith("gpu:") ? (snapshot?.gpus.find((gpu) => `gpu:${gpu.index}` === selected) ?? null) : null,
  );
  let selectedNetworks = $derived(
    selected === "network:other"
      ? foldedNetworks
      : selected.startsWith("network:")
        ? directNetworks.filter((network) => `network:${network.name}` === selected)
        : [],
  );
</script>

<section class="page reading performance-page performance-workspace-page">
  <header class="page-head compact">
    <div class="title-block">
      <h1>Performance</h1>
    </div>
    <div class="performance-sample-meta">
      <span>Sample</span>
      <strong>{snapshot ? `${(snapshot.sampleMs / 1000).toFixed(1)} s` : "—"}</strong>
    </div>
  </header>

  <div class="performance-workspace">
    <Rail items={railItems} {selected} onSelect={(id) => (selected = id)} />
    <div class="performance-detail">
      {#key selected}
        <div class="resource-stage">
          {#if selected === "cpu"}
            <CpuPanel {snapshot} {history} {onOpenProcess} />
          {:else if selected === "memory"}
            <MemoryPanel {snapshot} {history} {onOpenProcess} />
          {:else if selectedDisk}
            <DiskPanel {snapshot} {history} disk={selectedDisk} {onOpenProcess} />
          {:else if selectedNetworks.length > 0}
            <NetworkPanel {snapshot} {history} networks={selectedNetworks} {onOpenProcess} />
          {:else if selectedGpu}
            <GpuPanel {snapshot} {history} gpu={selectedGpu} {onOpenProcess} />
          {:else if selected === "energy"}
            <EnergyPanel {snapshot} {history} {onOpenProcess} />
          {:else if selected === "thermals"}
            <ThermalPanel {snapshot} {history} {onOpenProcess} />
          {/if}
        </div>
      {/key}
    </div>
  </div>
</section>
