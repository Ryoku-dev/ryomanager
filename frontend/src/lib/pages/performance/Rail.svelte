<script lang="ts">
  import ResourceIcon from "./ResourceIcon.svelte";
  import Picker from "../../components/Picker.svelte";
  import type { RailItem } from "./format";

  let {
    items,
    selected,
    onSelect,
  }: {
    items: RailItem[];
    selected: string;
    onSelect: (id: string) => void;
  } = $props();
  const current = $derived(items.find((i) => i.id === selected));
  const resources = $derived(
    items.map(({ id, label }) => ({
      id,
      label:
        id === "network:other"
          ? "Virtual network"
          : id.startsWith("network:")
            ? "Network · " + label
            : id.startsWith("disk:")
              ? "Disk · " + label
              : label,
    })),
  );
</script>

<div class="resources">
  <Picker label="Performance resource" choices={resources} value={selected} choose={onSelect} />
  {#if current}<ResourceIcon id={current.id} /><span>{current.meta}</span>{/if}
</div>

<style>
  .resources {
    display: flex;
    align-items: center;
    gap: 13px;
    margin-bottom: 21px;
    color: var(--ryo-ink-muted);
  }
  .resources span {
    min-width: 0;
    overflow-wrap: anywhere;
  }
  .resources :global(svg) {
    flex: none;
  }
</style>
