<script lang="ts" generics="T extends string">
  import { onMount, tick } from "svelte";

  let {
    label,
    choices,
    value,
    checked,
    choose,
    disabled = false,
  }: {
    label: string;
    choices: readonly { id: T; label: string }[];
    value?: T;
    checked?: readonly T[];
    choose: (key: T) => void;
    disabled?: boolean;
  } = $props();

  const id = $props.id();
  let trigger: HTMLButtonElement;
  let menu: HTMLDivElement;
  const current = $derived(choices.find((item) => item.id === value)?.label ?? label);
  function openWithArrow(event: KeyboardEvent) {
    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault();
      trigger.click();
    }
  }

  onMount(() => {
    const select = async (event: Event) => {
      const { item } = (event as CustomEvent<{ item: HTMLElement }>).detail;
      const choice = choices.find((c) => c.id === item.dataset.key);
      if (choice) choose(choice.id);
      // The kit optimistically chooses immediately. A system setting only
      // becomes current once the service has confirmed it.
      await tick();
      if (!trigger?.isConnected || checked) return;
      const text = trigger.querySelector(".l-picker-value");
      if (text && text.textContent !== current) text.textContent = current;
      for (const option of menu.querySelectorAll<HTMLElement>('[role="option"]')) {
        option.setAttribute("aria-selected", String(option.dataset.key === value));
      }
    };
    menu.addEventListener("lithic:select", select);
    return () => menu.removeEventListener("lithic:select", select);
  });
</script>

<button
  type="button"
  class="l-picker l-cut"
  class:multi={!!checked}
  bind:this={trigger}
  data-l-popover={id}
  aria-controls={id}
  aria-haspopup={checked ? "menu" : "listbox"}
  aria-expanded="false"
  aria-label={checked ? label : label + ", " + current}
  {disabled}
  onkeydown={openWithArrow}
>
  {#key current}<span class="l-picker-value">{current}</span>{/key}
  {#if !checked}<span aria-hidden="true" class="measure">
      {#each choices as item}<span>{item.label}</span>{/each}
    </span>{/if}
  <span class="l-glyph" aria-hidden="true">expand_more</span>
</button>
<div
  bind:this={menu}
  {id}
  popover="manual"
  class="l-popover l-menu l-cut"
  role={checked ? "menu" : "listbox"}
  aria-label={label}
>
  {#each choices as item (item.id)}
    {#if checked}
      <button
        type="button"
        class="l-menu-item"
        role="menuitemcheckbox"
        tabindex="-1"
        data-key={item.id}
        aria-checked={checked.includes(item.id)}
      >
        <span aria-hidden="true" class="option-plane l-cut ornament"></span>
        <span class="l-menu-item-label">{item.label}</span>
      </button>
    {:else}
      <button
        type="button"
        class="l-menu-item"
        role="option"
        tabindex="-1"
        data-key={item.id}
        aria-selected={value === item.id}
      >
        <span aria-hidden="true" class="option-plane l-cut ornament"></span>
        <span class="l-menu-item-label">{item.label}</span>
      </button>
    {/if}
  {/each}
</div>

<style>
  .l-picker {
    width: max-content;
    max-width: var(--lithic-size-settings-control-max, 320px);
    grid-template-columns: minmax(0, auto) var(--lithic-size-picker-arrow);
  }
  :global(:root[data-engraved]) .l-picker {
    grid-template-rows: 0 auto;
  }
  .l-picker.multi {
    min-width: 0;
  }
  .measure,
  .measure span {
    display: grid;
    grid-area: value;
    visibility: hidden;
    pointer-events: none;
  }
  .measure {
    min-width: 0;
    height: 0;
    white-space: nowrap;
  }
  .measure span {
    grid-area: 1/1;
    font: var(--lithic-type-body-weight) var(--lithic-type-body-size)/var(--lithic-type-body-line)
      var(--lithic-type-body-family);
  }
  :global(:root[data-engraved]) .l-menu-item::before {
    display: none;
  }
  .l-menu-item .option-plane {
    position: absolute;
    pointer-events: none;
    inset: 0 var(--lithic-space-s1);
    z-index: -1;
    --l-fill: var(--l-plane-fill);
    --l-cut: var(--lithic-cut-mid);
    --l-stroke: var(--l-ring-color);
    --l-stroke-width: var(--lithic-size-focus-ring-width);
  }
  .l-glyph {
    transition: transform var(--lithic-motion-select) var(--chisel);
  }
  /* WebKit does not narrow the items when the scrollbar appears, so the long menu always has one. */
  .l-menu[role="menu"] > :global(.l-menu__viewport) {
    overflow-y: scroll;
  }
  .l-menu:not([data-l-open]) {
    display: none;
  }
</style>
