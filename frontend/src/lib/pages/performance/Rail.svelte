<script lang="ts">
  import ResourceIcon from "./ResourceIcon.svelte";
  import { formatGpuName, type RailItem } from "./format";

  let { items = [], selected = "cpu", onSelect }: {
    items?: RailItem[];
    selected?: string;
    onSelect: (id: string) => void;
  } = $props();

  let chooser: HTMLDetailsElement;
  let trigger: HTMLElement;
  let current = $derived(items.find(item => item.id === selected));
  const groups = [
    { label: "Processor and memory", matches: (id: string) => id === "cpu" || id === "memory" },
    { label: "Storage", matches: (id: string) => id.startsWith("disk:") },
    { label: "Network", matches: (id: string) => id.startsWith("network:") },
    { label: "Graphics", matches: (id: string) => id.startsWith("gpu:") },
    { label: "Power and temperature", matches: (id: string) => id === "energy" || id === "thermals" },
  ];

  function name(item: RailItem) {
    return item.id === "network:other" ? "Virtual interfaces" : item.label;
  }

  function subtitle(item: RailItem) {
    return item.id.startsWith("gpu:") ? formatGpuName(item.meta) : item.meta;
  }

  function choose(id: string) {
    onSelect(id);
    chooser.open = false;
    trigger.focus();
  }

  function dismiss(event: PointerEvent) {
    if (chooser?.open && event.target instanceof Node && !chooser.contains(event.target)) chooser.open = false;
  }

  function keydown(event: KeyboardEvent) {
    if (event.key === "Escape" && chooser?.open) {
      event.preventDefault();
      chooser.open = false;
      trigger.focus();
    }
  }
</script>

<svelte:window onpointerdown={dismiss} onkeydown={keydown} />

<div class="resource-controls">
  <details class="resource-chooser" bind:this={chooser}>
    <summary bind:this={trigger} aria-label="Choose performance resource">
      <span class="resource-trigger-icon"><ResourceIcon id={selected} /></span>
      <span class="resource-trigger-copy"><small>Resource</small><strong>{current ? name(current) : "CPU"}</strong></span>
      <svg class="resource-chevron" viewBox="0 0 16 16" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.5" aria-hidden="true"><path d="m4 6 4 4 4-4"/></svg>
    </summary>
    <div class="resource-menu" aria-label="Available resources">
      {#each groups as group (group.label)}
        {@const members = items.filter(item => group.matches(item.id))}
        {#if members.length}
          <section class="resource-group" aria-label={group.label}>
          <div class="resource-group-label"><span>{group.label}</span><i></i></div>
          {#each members as item (item.id)}
            <button type="button" class:active={selected === item.id} aria-pressed={selected === item.id} onclick={() => choose(item.id)}>
              <span class="resource-row-icon"><ResourceIcon id={item.id} /></span>
              <span class="resource-row-copy">
                <strong>{name(item)}</strong>
                <small title={subtitle(item)}>{subtitle(item)}</small>
              </span>
              <span class="resource-value" title={item.reason ?? ""}>{item.headline ?? "—"}</span>
            </button>
          {/each}
          </section>
        {/if}
      {/each}
    </div>
  </details>
  <div class="resource-shortcuts" aria-label="Common resources">
    {#each items.filter(item => item.id === "cpu" || item.id === "memory" || item.id === "gpu:0") as item (item.id)}
      <button type="button" class:active={selected === item.id} aria-pressed={selected === item.id} onclick={() => choose(item.id)}>{item.id === "gpu:0" ? "GPU" : item.label}</button>
    {/each}
  </div>
</div>
