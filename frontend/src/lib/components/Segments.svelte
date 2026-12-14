<script lang="ts" generics="T extends string">
  import { onMount } from "svelte";
  import { selectSegment } from "../../vendor/lithic/web/segmented.js";

  let {
    label,
    choices,
    value,
    choose,
    disabled = false,
  }: {
    label: string;
    choices: readonly { id: T; label: string }[];
    value: T;
    choose: (value: T) => void;
    disabled?: boolean;
  } = $props();
  let group: HTMLDivElement;

  function place() {
    const button = group.querySelector('.l-segment[aria-checked="true"]');
    if (button) selectSegment(group, button, { notify: false });
  }
  $effect(() => {
    if (value !== group.dataset.value) place();
  });
  onMount(() => {
    const resize = new ResizeObserver(place);
    resize.observe(group);
    return () => resize.disconnect();
  });
</script>

<div
  bind:this={group}
  class="l-segmented l-cut"
  role="radiogroup"
  aria-label={label}
  onchange={() => choose(group.dataset.value as T)}
  aria-disabled={disabled}
>
  {#each choices as item (item.id)}
    <button
      type="button"
      class="l-segment"
      role="radio"
      data-value={item.id}
      tabindex={value === item.id ? 0 : -1}
      aria-checked={value === item.id}
      {disabled}
    >
      {item.label}
    </button>
  {/each}
</div>
