<script lang="ts">
  import { onMount } from "svelte";
  let { label, cancel }: { label: string; cancel?: () => void } = $props();
  let visible = $state(false);
  let slow = $state(false);
  onMount(() => {
    const wait = window.setTimeout(() => (visible = true), 1000);
    const progress = window.setTimeout(() => (slow = true), 10000);
    return () => {
      clearTimeout(wait);
      clearTimeout(progress);
    };
  });
</script>

{#if visible}
  <div class="controls" role="status">
    {#if !slow}<span class="l-working" aria-busy="true" aria-hidden="true"></span>{/if}
    {label}
    {#if slow}
      <div
        class="l-blade l-blade-progress"
        role="progressbar"
        aria-label={label}
        aria-busy="true"
        data-indeterminate="true"
      ></div>
    {/if}
    {#if cancel}<button class="l-plaque l-line" onclick={cancel}>Cancel</button>{/if}
  </div>
{/if}

<style>
  .controls {
    padding-block: 13px;
    color: var(--ryo-ink-muted);
  }
  .l-blade {
    flex: 1;
    min-width: 89px;
  }
</style>
